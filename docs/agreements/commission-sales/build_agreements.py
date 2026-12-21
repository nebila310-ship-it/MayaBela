#!/usr/bin/env python3
"""Generate three named MaJo-Bridge commission sales agreements."""

from pathlib import Path

HERE = Path(__file__).resolve().parent

REPS = [
    {
        "file": "eman-adam.html",
        "full_name": "Eman Adam",
        "phone": "+251 986 317 596",
        "ref": "MBT-CSA-2027-001",
    },
    {
        "file": "afomia-fekade.html",
        "full_name": "Afomia Fekade",
        "phone": "+251 988 173 131",
        "ref": "MBT-CSA-2027-002",
    },
    {
        "file": "siham-redwan.html",
        "full_name": "Siham Redwan",
        "phone": "+251 973 668 613",
        "ref": "MBT-CSA-2027-003",
    },
]


def body(rep: dict) -> str:
    name = rep["full_name"]
    phone = rep["phone"]
    ref = rep["ref"]
    return f"""    <header class="brand">
      <img src="majo-bridge-logo.png" alt="MaJo-Bridge Technology and Events PLC" />
      <div class="brand-meta">
        <h1>MaJo-Bridge Technology and Events PLC</h1>
        <p class="sub">MaJo Bridge OS · Smart School for Ethiopia · CBDO desk</p>
        <p class="tiny">
          Addis Ababa · majobridgetech@gmail.com<br />
          Tel +251 911 646 444 · WhatsApp +251 912 798 279<br />
          Live product: mayabela.pages.dev · Marketing: smartschool.majobridge.com
        </p>
      </div>
    </header>

    <div class="doc-title">
      <h2>Commission Sales Representative Agreement</h2>
      <p>Three-month field sales engagement for <strong>Majo Bridge OS</strong> (MaJo e-School Bridge)</p>
      <p>Agreement Ref: <strong>{ref}</strong> · Issued: 21 December 2026 · Term: <strong>1 January 2027 – 31 March 2027</strong></p>
    </div>

    <div class="meta-grid">
      <div class="meta-card">
        <strong>The Company</strong>
        MaJo-Bridge Technology and Events PLC<br />
        Represented by: <strong>Nebil Ahmed</strong><br />
        General Manager / CBDO desk<br />
        Tel: +251 911 646 444 · Email: majobridgetech@gmail.com
      </div>
      <div class="meta-card">
        <strong>The Representative</strong>
        <strong>{name}</strong><br />
        Phone / WhatsApp: <strong>{phone}</strong><br />
        National ID / TIN: _______________________________
      </div>
    </div>

    <h3>1. Nature of this Agreement</h3>
    <p>
      This is a <strong>commission-only independent contractor agreement</strong>. It is not an employment
      contract, not a salary, not a fuel or airtime allowance, and not an exclusive territory grant unless
      the CBDO desk later writes that in a signed addendum. The Representative may not sign school
      contracts, invoice schools, collect school fees or cash, or hire sub-agents in the Company’s name.
    </p>
    <p>
      Live schools already on the OS include Lebawi International Academy and Fnote-Ra’ey Academy.
      The Representative sells only the shipped product at <strong>mayabela.pages.dev</strong>, using the
      approved talking points in Annex B. No invented modules. No price the CBDO desk has not confirmed.
    </p>

    <h3>2. Term</h3>
    <p>
      The Term is <strong>three (3) calendar months</strong>: from <strong>1 January 2027</strong> to
      <strong>31 March 2027</strong> (East Africa Time), unless ended earlier under clause 11.
      Either Party may offer a written renewal before the last Friday of the Term. Commission on
      Qualifying Schools originated in the Term remains payable after the Term when the school’s money
      is actually received (clause 6).
    </p>

    <h3>3. Duties</h3>
    <ol>
      <li>Keep a named school list filed with the CBDO desk. Do not sell “in general” without a territory list.</li>
      <li>Map schools in week 1; first contact with owner, director or finance in week 2; live demo of
          administration, teacher, parent and transport doors in week 3; written interest or signed next
          step in week 4 — then repeat for the rest of the Term.</li>
      <li>Introduce MaJo-Bridge before every demo. Use only a demo login the CBDO desk issued.</li>
      <li>Hand every letter of interest to the CBDO desk within 24 hours. The Company signs contracts.</li>
      <li>Protect children’s data: no screenshots of live student rows; no sharing of admin passwords;
          no student data left on a personal device.</li>
      <li>Follow the dressing code in Annex C on every school visit.</li>
      <li>File the Friday report and attend the fortnightly virtual meeting (clause 8). These are mandatory.</li>
    </ol>

    <h3>4. Commission structure</h3>
    <p>
      Commission is calculated on <strong>Net Received</strong> (clause 5) from <strong>Qualifying Schools</strong>
      the Representative originated and that the CBDO desk recorded as theirs. A Qualifying School is a
      school that signs with MaJo-Bridge and from which MaJo-Bridge has actually received payment
      (half or full — clause 6). Teachers, parents, drivers and staff logins are not billed per seat;
      the school bill is active students × the contracted rate.
    </p>
    <table>
      <thead>
        <tr>
          <th>Qualifying Schools originated in the Term</th>
          <th>Commission rate on Net Received</th>
        </tr>
      </thead>
      <tbody>
        <tr><td>Up to five (1–5) schools</td><td><strong>7%</strong></td></tr>
        <tr><td>Six to ten (6–10) schools</td><td><strong>8.5%</strong></td></tr>
        <tr><td>Eleven (11) or more schools</td><td><strong>10%</strong></td></tr>
      </tbody>
    </table>
    <p>
      The rate is set by the <em>number</em> of Qualifying Schools credited to the Representative in the Term
      (and those originated in the Term that become Qualifying after the Term when payment arrives).
      At five schools the rate is 7%. At ten schools the rate is 8.5%. From the eleventh school the rate
      is 10%. The applicable rate applies to Net Received from all of that Representative’s Qualifying
      Schools in the Term (not only the schools above the band).
    </p>

    <h3>5. Net Received, tax and internal direct costs</h3>
    <p>
      <strong>Gross Received</strong> is money MaJo-Bridge actually receives from the school (bank, transfer
      or other cleared funds) for invoices on a Qualifying School the Representative originated.
    </p>
    <p>
      <strong>Net Received</strong> = Gross Received
      <strong>minus</strong> applicable Ethiopian government tax the Company must withhold or that is
      charged on the commission
      <strong>minus</strong> <em>internal direct costs</em> the Company reasonably incurred on that sale
      (for example extra printing, a founder co-visit, courier, or a second demo account requested for
      that school). Internal direct costs will be shown on the commission statement. Ordinary company
      overhead (office, product, CBDO desk) is not charged as a direct cost.
    </p>
    <div class="highlight">
      Commission = (applicable rate in clause 4) × Net Received.<br />
      The Representative does not invoice the school. The Representative does not collect cash.
    </div>

    <h3>6. When commission is paid (half or full)</h3>
    <p>
      All payable commission is due <strong>only after MaJo-Bridge has received the school’s actual money</strong>.
      If the school pays <strong>half</strong> (or any instalment), commission on that received amount is
      calculated when those funds clear. If the school later pays the <strong>full</strong> remaining balance,
      commission on that later amount is calculated when those funds clear. Unpaid invoices earn no
      commission. Refunds or chargebacks reverse the related commission.
    </p>
    <p>
      The Company will issue a short commission statement and pay the Representative by bank transfer
      within fourteen (14) days after Net Received is determined for that instalment, unless a reporting
      default under clause 8 is pending.
    </p>

    <h3>7. 2027 company appreciation (vehicle or cash)</h3>
    <div class="highlight">
      If MaJo-Bridge Technology and Events PLC reaches <strong>Ethiopian Birr 500,000,000
      (five hundred million)</strong> in company sales in the <strong>2027 physical / fiscal year</strong>
      (1 January 2027 – 31 December 2027, unless the Company notifies the Ethiopian fiscal year in writing),
      the Company promises, as appreciation, to each then-eligible commission-based personnel either:
      <ul>
        <li>a motor vehicle worth about <strong>ETB 5,000,000</strong>, or</li>
        <li><strong>ETB 5,000,000 cash</strong> equivalent,</li>
      </ul>
      at the Company’s choice of form. This is a company-wide appreciation for all commission-based
      personnel, not a per-school commission and not a salary.
    </div>
    <p>
      The Representative is eligible for this appreciation if they complete this Term in good standing
      (not terminated for cause under clause 11) and are still a commission representative of the Company
      on the date the Company certifies the 2027 sales result, unless the Company includes them in writing
      as remaining eligible after this Term. The amount is subject to government tax. It does not vest
      during this three-month Term; it is assessed after the 2027 year result is certified.
    </p>

    <h3>8. Reporting mechanism (mandatory)</h3>
    <p>Every representative uses the same rhythm so the desk can score the month equally.</p>
    <table>
      <thead>
        <tr><th>When</th><th>What</th><th>Where</th></tr>
      </thead>
      <tbody>
        <tr>
          <td><strong>Every Friday, 08:30 East Africa Time</strong></td>
          <td>Pipeline report, even in a week with zero demos</td>
          <td>Posted on the CBDO <strong>WhatsApp group</strong> the Representative is added to after signing. Copy may also go to majobridgetech@gmail.com. Subject style: Pipeline — {name} — week ending [date]</td>
        </tr>
        <tr>
          <td><strong>Every two weeks, Friday 08:30 East Africa Time</strong></td>
          <td>Virtual meeting with the CBDO desk</td>
          <td>Link issued on the WhatsApp group. Attendance is personal; sending only a message is not attendance.</td>
        </tr>
      </tbody>
    </table>
    <p>
      Pipeline stages, in this order only: Listed → Contacted → Demo booked → Demo done → Letter of interest
      → Contract with MaJo-Bridge → Paid. Columns: School, City, Stage, Next step &amp; date, Blocker.
    </p>
    <div class="warn">
      <strong>Mandatory.</strong> Missing a Friday 08:30 WhatsApp report, or missing a fortnightly Friday
      08:30 virtual meeting, without prior written (WhatsApp) excuse accepted by the CBDO desk, is a
      reporting default. A reporting default:
      <ol>
        <li>is <strong>subject to deduction from commission</strong> then due or next due (the desk will
            state the amount on the statement, up to 20% of that instalment for a first default, and up
            to 50% for a repeat default in the same Term); and</li>
        <li><strong>may later lead to termination</strong> of this Agreement under clause 11, including
            after a second unjustified default in the Term.</li>
      </ol>
    </div>

    <h3>9. Territory, conflicts and conduct</h3>
    <ul>
      <li>The Representative may not sign for MaJo-Bridge.</li>
      <li>A school already in another representative’s “Demo done” or later stage is not theirs to reopen.</li>
      <li>Other school software currently sold: _________________ (write “none” if none).</li>
      <li>Relatives who own or run a school they might pitch: _________________ (write “none” if none).</li>
      <li>Cities / sub-cities they will cover: _______________________________________________</li>
    </ul>

    <h3>10. Intellectual property and brand</h3>
    <p>
      Majo Bridge OS, the sell pack, demo logins, badges and this stationery remain the Company’s.
      The Representative may use them only to sell for MaJo-Bridge during the Term. Copying the header
      for a different product is not allowed.
    </p>

    <h3>11. Termination</h3>
    <ul>
      <li>Either Party may end this Agreement with seven (7) days’ written notice (WhatsApp or email) without cause.</li>
      <li>The Company may terminate immediately for: invented prices or modules; collecting school money;
          data misuse; a second reporting default in the Term; or conduct that harms a school or the brand.</li>
      <li>On termination, demo logins and badges are returned. Commission already earned on Net Received
          before the termination date remains payable, minus lawful deductions, unless termination was for
          collecting school money or data misuse.</li>
    </ul>

    <h3>12. Governing law</h3>
    <p>
      Laws of the Federal Democratic Republic of Ethiopia. Amicable settlement first (15 business days);
      then the competent courts in Addis Ababa.
    </p>

    <h3>13. Entire agreement</h3>
    <p>
      This Agreement and its Annexes are the whole deal on commission field sales for the Term.
      The proposal template MBT-SALES-TPL-2026 is the application form; this signed Agreement is the
      contract. Changes are valid only if signed or clearly confirmed in writing by the CBDO desk.
    </p>

    <h3>14. Acceptance</h3>
    <p>
      {name} confirms they have read the dressing code, reporting rules, commission bands, payment
      (after actual receipt, half or full), tax and direct-cost deductions, and the 2027 appreciation
      promise, and will follow them.
    </p>

    <div class="sig-grid">
      <div class="sig">
        <div class="who">Nebil Ahmed</div>
        <div class="role">General Manager · CBDO desk<br />MaJo-Bridge Technology and Events PLC<br />Tel: +251 911 646 444</div>
        <p style="margin-top:16px">Signature: ______________________</p>
        <p>Date: __________________________</p>
        <p>Company stamp:</p>
      </div>
      <div class="sig">
        <div class="who">{name}</div>
        <div class="role">Commission sales representative<br />Phone: {phone}</div>
        <p style="margin-top:16px">Signature: ______________________</p>
        <p>Date: __________________________</p>
        <p>National ID / TIN: _____________</p>
      </div>
    </div>

    <div class="page-break"></div>
    <h3>Annex A — Weekly and fortnightly calendar (Term)</h3>
    <p>All times 08:30 East Africa Time. WhatsApp group = weekly report. Virtual meeting = every second Friday.</p>
    <table>
      <thead>
        <tr><th>Friday</th><th>WhatsApp pipeline report</th><th>Virtual meeting</th></tr>
      </thead>
      <tbody>
        <tr><td>8 January 2027</td><td>Yes</td><td>Yes (first meeting)</td></tr>
        <tr><td>15 January 2027</td><td>Yes</td><td>—</td></tr>
        <tr><td>22 January 2027</td><td>Yes</td><td>Yes</td></tr>
        <tr><td>29 January 2027</td><td>Yes</td><td>—</td></tr>
        <tr><td>5 February 2027</td><td>Yes</td><td>Yes</td></tr>
        <tr><td>12 February 2027</td><td>Yes</td><td>—</td></tr>
        <tr><td>19 February 2027</td><td>Yes</td><td>Yes</td></tr>
        <tr><td>26 February 2027</td><td>Yes</td><td>—</td></tr>
        <tr><td>5 March 2027</td><td>Yes</td><td>Yes</td></tr>
        <tr><td>12 March 2027</td><td>Yes</td><td>—</td></tr>
        <tr><td>19 March 2027</td><td>Yes</td><td>Yes</td></tr>
        <tr><td>26 March 2027</td><td>Yes (close of Term report)</td><td>—</td></tr>
      </tbody>
    </table>
    <p>If a Friday is a public holiday, the desk will name the replacement slot on the WhatsApp group the day before.</p>

    <h3>Annex B — Approved selling points (use these; do not invent modules)</h3>
    <h4>Administration (owner, director, finance, HR)</h4>
    <ul>
      <li>One desk for the school day: admissions, fees, payroll, stores, reports.</li>
      <li>Fee invoices, receipts and a double-entry ledger.</li>
      <li>Ethiopian payroll with tax and pension.</li>
      <li>Each school’s data stays in its own tenancy — School A cannot read School B.</li>
      <li>Live modules the school can switch on; it does not wait for a custom build.</li>
      <li>English, Amharic and Afaan Oromo. Web, Android and iOS.</li>
    </ul>
    <h4>Teacher</h4>
    <ul>
      <li>Class lists, attendance, homework and marks on one desk.</li>
      <li>Marks go through approve → publish, so parents see only released results.</li>
      <li>Own login. Temporary password on the access sheet; they change it on first sign-in.</li>
    </ul>
    <h4>Parent</h4>
    <ul>
      <li>Phone view of class, attendance, results, fees and messages.</li>
      <li>School bus on the map when the school uses transport.</li>
      <li>They link a child with school ID + date of birth — not a public student list.</li>
      <li>The school’s own name and crest on the login.</li>
    </ul>
    <h4>Transport</h4>
    <ul>
      <li>Route, boarding and live GPS for school buses.</li>
      <li>Driver login is separate from the classroom desk.</li>
      <li>Parents assigned that bus can see the trip — other families cannot.</li>
      <li>Reset password from the admin portal when a driver loses access.</li>
    </ul>
    <p>
      Say once to every school: one operating system, not five apps; unique temporary password and forced
      change on first login; support Monday–Saturday, 09:00–18:00 East Africa Time.
    </p>
    <p>
      Suggested 20-minute demo order: (1) school login with crest (2) admin dashboard (3) teacher attendance
      (4) parent phone (5) bus map.
    </p>

    <h3>Annex C — Dressing code (field visits)</h3>
    <ul>
      <li>MaJo-Bridge badge or printed ID visible. One-page product sheet and a demo login the desk issued.</li>
      <li>Men: navy, charcoal or black trousers; collared shirt (white or light blue preferred); closed dark shoes.</li>
      <li>Women: modest professional wear (trousers, skirt below the knee, or suit); collared or modest blouse; closed shoes. No sportswear on school visits.</li>
      <li>All: clean, ironed, no political or club slogans, no ripped denim, no slippers. Phone on silent in the director’s office.</li>
      <li>Respect the school’s dress and visiting rules when the school asks.</li>
      <li>Demo kit: charged laptop or tablet, backup hotspot, printed one-pager.</li>
    </ul>

    <h3>Annex D — Commission worked example</h3>
    <p>
      Example only: the Representative is credited with 7 Qualifying Schools in the Term (band 6–10 → 8.5%).
      School A pays ETB 200,000 in February (half) and ETB 200,000 in April (balance). Direct costs on School A
      are ETB 2,000. Ignoring tax for the example: February Net Received 198,000 → commission 16,830 when
      the half clears. April Net Received 200,000 → commission 17,000 when the balance clears. If a Friday
      report was missed that month, clause 8 may deduct from that instalment.
    </p>

    <div class="footer-note">
      {ref} · {name} · {phone}<br />
      MaJo-Bridge Technology and Events PLC · Commission sales · Majo Bridge OS<br />
      +251 911 646 444 · majobridgetech@gmail.com · mayabela.pages.dev<br />
      Stationery aligned with MBT-SALES-TPL-2026. Confidential — for execution with the named Representative.
    </div>
"""


def page(rep: dict, inner: str) -> str:
    name = rep["full_name"]
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>Commission Agreement — {name} × MaJo-Bridge</title>
  <link rel="stylesheet" href="agreement.css" />
</head>
<body>
  <div class="toolbar">
    <button type="button" onclick="window.print()">Print / Save as PDF</button>
    <a href="index.html">All three agreements</a>
  </div>
  <article class="sheet">
{inner}
  </article>
</body>
</html>
"""


def index_html() -> str:
    items = "\n".join(
        f'      <li><a href="{r["file"]}">{r["full_name"]}</a> — {r["phone"]} — {r["ref"]}</li>'
        for r in REPS
    )
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>MaJo-Bridge commission agreements — Q1 2027</title>
  <link rel="stylesheet" href="agreement.css" />
</head>
<body>
  <div class="toolbar">
    <button type="button" onclick="window.print()">Print / Save as PDF</button>
  </div>
  <article class="sheet">
    <header class="brand">
      <img src="majo-bridge-logo.png" alt="MaJo-Bridge Technology and Events PLC" />
      <div class="brand-meta">
        <h1>MaJo-Bridge Technology and Events PLC</h1>
        <p class="sub">CBDO desk · three-month commission pack</p>
        <p class="tiny">Issued 21 December 2026 · Term 1 January 2027 – 31 March 2027</p>
      </div>
    </header>
    <div class="doc-title">
      <h2>Commission sales agreements</h2>
      <p>Open each name, then Print → Save as PDF. Same commercial terms; only the Representative changes.</p>
    </div>
    <ul class="index-list">
{items}
    </ul>
    <h3>Same terms in every file</h3>
    <ul>
      <li>Commission: 1–5 schools 7% · 6–10 schools 8.5% · 11+ schools 10%, on money MaJo-Bridge actually receives (half or full).</li>
      <li>Tax and internal direct costs come off before commission.</li>
      <li>Every Friday 08:30 EAT: WhatsApp group pipeline report. Every two weeks Friday 08:30: virtual meeting. Mandatory — deduction, then possible termination.</li>
      <li>If 2027 company sales reach ETB 500,000,000, each eligible commission person: car ~ ETB 5,000,000 or ETB 5,000,000 cash.</li>
    </ul>
  </article>
</body>
</html>
"""


def main() -> None:
    HERE.joinpath("index.html").write_text(index_html(), encoding="utf-8")
    for rep in REPS:
        HERE.joinpath(rep["file"]).write_text(page(rep, body(rep)), encoding="utf-8")
        print("wrote", rep["file"])


if __name__ == "__main__":
    main()
