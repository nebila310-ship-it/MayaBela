export const MIN_PASSWORD_LENGTH = 12;

const DENIED_PASSWORDS = new Set([
  "welcome12!",
  "welcome1",
  "1234",
  "123456",
  "12345678",
  "1234567890",
  "password",
  "password1",
  "admin123",
  "admin123456",
  "qwerty",
  "letmein",
  "eduaba@2026",
]);

export function isDeniedPassword(password: string): boolean {
  return DENIED_PASSWORDS.has(password.trim().toLowerCase());
}

export function passwordPolicyError(
  password: string,
  username?: string,
): string | null {
  if (typeof password !== "string" || password.length < MIN_PASSWORD_LENGTH) {
    return `Password must be at least ${MIN_PASSWORD_LENGTH} characters.`;
  }
  if (isDeniedPassword(password)) {
    return "Choose a stronger password.";
  }
  if (
    !/[a-z]/.test(password) ||
    !/[A-Z]/.test(password) ||
    !/[0-9]/.test(password) ||
    !/[^A-Za-z0-9]/.test(password)
  ) {
    return "Password must include upper, lower, number, and symbol.";
  }
  const user = String(username || "").trim().toLowerCase();
  if (user.length >= 4 && password.toLowerCase().includes(user)) {
    return "Password must not contain the username.";
  }
  return null;
}
