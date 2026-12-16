# MajoBridge — reply to the 15 December 2026 assessment

This is the remediation status for the assessment titled *MajoBridge OS Security Assessment* (cover date 15 December 2026, tenant MAL838). The cover calls the document Final. The conclusion still calls it a draft and says further parts will be merged. Appendix C, cited for the privacy check and the score mismatches, is not in the PDF we received.

The findings index has **29 numbered findings**. Seven earlier observations were merged into those 29. This reply uses the 29 numbers in the index.

Nothing in this note is a claim that the live Mayu school already behaves this way. The code is in the repository. It is on the live school only after both of the following happen:

1. The December SQL migrations are applied to project `hwkiihonthueadbhcvfi`. Merging to `master` does not apply them. The migrations that close this assessment are `20261216120000_insa_vapt_remaining_gates.sql` and `20261216180000_insa_report_closeout.sql`, plus the earlier December authorization migrations already on `master`.
2. The edge functions on `master` are deployed. The existing “Deploy reset email functions” workflow deploys them when `master` changes.

Until those two steps are done and the same checks are repeated against the live school, the status below is **fixed in code, not yet retested on Mayu**. Rows that say closed on the live school or the live project were confirmed by the owner on 16 December 2026.

Passwords, session tokens, and student records are not included here.

## What each finding is now

| # | What the assessment reported | Status in this codebase |
| --- | --- | --- |
| 1 | A student could delete learning materials and grade reports | Closed in code on `master`. Deletes of those collections are no longer allowed for a student. |
| 2 | Student lookup before login returned a name, class, and id | **Partial.** The lookup still has no session, because a parent uses it before an account exists. A match now returns only `{ok: true}`. Name, class, date of birth, and guardian fields are not returned. The same rate limit remains. |
| 3 | A discipline report could name another person as the reporter and pick its own id | Closed in code. A new case takes the reporter from the signed-in account, takes the student and class from the roster, and receives a server-chosen id. A teacher who is not on the discipline desk can file only for a class they are assigned. |
| 4 | A student could read exam questions and answer keys | Closed in code on `master`. |
| 5 | A student could download exam attachments | On the live school as of 16 December 2026. Exam question files and exam paper files are readable by the admin and a teacher. A student, parent, or driver cannot list or download those two folders. The owner applied that storage rule and confirmed the Dashboard still opens. This was not a student download retest. |
| 6 | A student could download another student’s photograph | On the live school as of 16 December 2026. A student photograph is readable by the admin, a teacher, the student in that photo, and a parent linked to that student. Another student’s photograph is not. The owner applied that storage rule and confirmed the Dashboard still opens. This was not a student download retest. |
| 7 | A section director could replace a whole learning-material record, including outside their class | On the live school as of 16 December 2026. A partial save is merged into the stored record. A teacher who is not the school admin, the librarian, or a full-access account can change a material only for a class they are assigned. The owner applied that guard and confirmed the Dashboard still opens. |
| 8 | Welfare records were readable with a general student permission | On the live school as of 16 December 2026. Health, counseling, IEP, medication, and SEL rows are limited to the school admin, a parent, or a teacher on the student-affairs, principal, vice-principal, or full-access desk. The owner applied that read rule and confirmed the Dashboard still opens. |
| 9 | Authenticator seeds were readable, and MFA was not checked at login | Closed on the live school by the owner on 16 December 2026. `20261216180000` copied the seeds and recovery-code hashes into a table the signed-in client cannot read, and removed them from the document the client can read. The owner replaced the two exposed seeds, on the admin account and on teacher Eman, and did not confirm enrolment, so authenticator sign-in stays off. Login asks for a code only when an enrolment already has `enabled: true`. The new seeds are on the private access sheet. They are not written here. |
| 10 | Any teacher could read every parent-link request, including the medical flag | On the live school as of 16 December 2026. A parent-link row is readable by the school admin and by the parent named on that row. The medical flag is stored on a separate admin-only row and removed from the link. The owner applied that read rule and confirmed the Dashboard still opens. |
| 11 | A password-reset request could be created without knowing the student | Closed in code. The request is stored only when the student exists and the date of birth matches the roster. The response does not say which of those checks failed. |
| 12 | The generic document API did not enforce the caller’s role | Closed in code on `master` for the collections covered by the December write and read policies. |
| 13 | TLS 1.2 still offers CBC ciphers (LUCKY13) | **Not an application change.** The certificate and cipher list are on Cloudflare. Closing this needs a Cloudflare TLS setting, then a rescan. |
| 14 | School records and authenticator material stayed in the browser after logout | Closed in code. Logout clears the on-device school cache and the in-memory authenticator material. Language, the last school name, and the remembered sign-in name are kept so the next sign-in still knows which school to open. |
| 15 | Auth-account rows were readable beyond the owner | On the live school as of 16 December 2026. A person can read their own row. The school admin can read the school’s rows. A teacher can read staff rows only with human-resources, principal, vice-principal, full-access, or account-management rights. The owner applied that read rule and confirmed the Dashboard still opens. |
| 16 | Any teacher could read the full staff directory | On the live school as of 16 December 2026. The directory is the admin, or a teacher with those same leadership or human-resources rights. Everyone else sees their own row. The owner applied that read rule and confirmed the Dashboard still opens. |
| 17 | Live bus positions were readable without a transport role | On the live school as of 16 December 2026. Positions are the admin, a driver, a parent, or a teacher with a transport role. The owner applied that read rule and confirmed the Dashboard still opens. |
| 18 | Students could read staff presence, including phone numbers | On the live school as of 16 December 2026. Presence is the admin, or the person’s own row. The owner applied that read rule and confirmed the Dashboard still opens. |
| 19 | Discipline records were not limited to the teacher’s class | Closed in code on `master` for reads. Finding 3 now also fixes who is recorded as the reporter on a new case. |
| 20 | A paid learning material was readable, and pointed at a public image | On the live school as of 16 December 2026 for the paywall. A student reads a row marked not free only when that student has an approved purchase. The public image host is unchanged. The owner applied that read rule and confirmed the Dashboard still opens. |
| 21 | An unauthenticated call reported that the platform PIN was configured | Closed in code. The status and load calls now require a session and do not look up the PIN. The setup screen asks for the current PIN, with a separate setup action. |
| 22 | Seven shared accounts did not all match the access sheet | Closed on the live school by the owner. Accounts that already matched the sheet were left as they were. The three that did not match — student Kidest Girma, teacher Eman, and driver Andualem Haile — received new passwords from the admin screen, and the owner signed in with each one. Those passwords are on the private access sheet sent with this reply. They are not written here. |
| 23 | Public sign-up is enabled on the auth service | Closed on the live project by the owner on 16 December 2026. Allow new users to sign up is off. Allow anonymous sign-ins and Allow manual linking are off. Confirm email stays off so existing accounts are not locked. Parent, student, teacher, and driver accounts are still created by the school admin API. |
| 24 | A student could read another student’s grade report | Closed in code on `master`. |
| 25 | The temporary-password template was stored on the school document | Closed in code. The template is moved to an admin-only row. Login reads it on the server and does not return it. Saving the school with an empty template does not wipe a template already stored. |
| 26 | Login returned the session, the profile, and the full school document | **Partial.** The school object in the login response no longer includes password fields or the temporary-password template. The rest of the school profile is still returned, because the app opens modules, the logo, and the school name from that object. |
| 27 | The sign-in screen shows version 1.0.6 build 7 | **Left as it is.** The testers use that label. It is informational. |
| 28 | Content-Security-Policy allows inline script, eval, and any image host, and responses had no cache header | **Partial.** Image sources are limited to this site, Supabase, and the map hosts the app uses. Inline script and eval remain, because the Flutter web build needs them. JSON from the edge functions now sends `Cache-Control: no-store`. A custom logo hosted on some other site will not load until that host is added. |
| 29 | Choosing the staff tile after a teacher sign-in deleted the session | Closed in code. The app keeps the session and selects the staff or teacher home that matches the account. |

## What we are not telling you is finished

- The owner applied `20261216180000` on the live project on 16 December 2026, then applied the read policy and the learning-material guard from `20261216120000`. The older function body in that file was not run again. The owner also applied a storage rule that blocks exam-folder downloads for anyone who is not an admin or a teacher, and a storage rule that blocks another student’s photograph. The owner confirmed the Dashboard still opens after each rule. This build’s edge functions are not deployed until they are merged and the deploy workflow finishes.
- Finding 13 stays open. It is the Cloudflare cipher list, and the school is not changing that certificate setting.
- The Dashboard check was one sign-in after the read policy. It was not a repeat of each tester check.
- Finding 2 still accepts the lookup without a session. It no longer returns the student profile.
- Appendix C was not in the PDF, so the privacy-check and score-mismatch notes in the conclusion could not be answered line by line.

## How this was checked

The local policy suite was replayed against a throwaway database, including the new closeout checks: a student cannot read a paid material without an approved purchase, a teacher cannot read a parent-link row, the medical flag is not on that row, an authenticator row has no seed, and the temporary-password template is not on the school row. The student-lookup and discipline-reporter unit tests passed. This was not a retest of the live Mayu school.
