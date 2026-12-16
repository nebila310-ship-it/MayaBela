/** RFC 6238 TOTP (HMAC-SHA1, 30s, 6 digits). Matches lib/services/totp.dart. */

const ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567";

function base32Decode(input: string): Uint8Array {
  const clean = input.toUpperCase().replace(/=+$/g, "").replace(/[^A-Z2-7]/g, "");
  const out: number[] = [];
  let buffer = 0;
  let bits = 0;
  for (const char of clean) {
    const value = ALPHABET.indexOf(char);
    if (value < 0) continue;
    buffer = (buffer << 5) | value;
    bits += 5;
    if (bits >= 8) {
      bits -= 8;
      out.push((buffer >> bits) & 0xff);
    }
  }
  return Uint8Array.from(out);
}

async function hotp(secret: string, counter: number): Promise<string> {
  const key = base32Decode(secret);
  const msg = new Uint8Array(8);
  let value = counter;
  for (let i = 7; i >= 0; i -= 1) {
    msg[i] = value & 0xff;
    value = Math.floor(value / 256);
  }
  const raw = new ArrayBuffer(key.byteLength);
  new Uint8Array(raw).set(key);
  const digest = new Uint8Array(
    await crypto.subtle.sign(
      "HMAC",
      await crypto.subtle.importKey(
        "raw",
        raw,
        { name: "HMAC", hash: "SHA-1" },
        false,
        ["sign"],
      ),
      msg,
    ),
  );
  const offset = digest[digest.length - 1] & 0x0f;
  const binary = ((digest[offset] & 0x7f) << 24) |
    ((digest[offset + 1] & 0xff) << 16) |
    ((digest[offset + 2] & 0xff) << 8) |
    (digest[offset + 3] & 0xff);
  return String(binary % 1_000_000).padStart(6, "0");
}

export async function totpMatches(secret: string, code: string): Promise<boolean> {
  const expected = code.trim();
  if (!/^\d{6}$/.test(expected) || !secret.trim()) return false;
  const counter = Math.floor(Date.now() / 1000 / 30);
  for (const skew of [-1, 0, 1]) {
    if (await hotp(secret, counter + skew) === expected) return true;
  }
  return false;
}
