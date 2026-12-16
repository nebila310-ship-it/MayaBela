# MajoBridge — reply to the 15 December 2026 assessment

This is the remediation status for the assessment titled *MajoBridge OS Security Assessment* (cover date 15 December 2026, tenant MAL838). The cover calls the document Final. The conclusion still calls it a draft and says further parts will be merged. Appendix C, cited for the privacy check and the score mismatches, is not in the PDF we received.

The findings index has **29 numbered findings**. Seven earlier observations were merged into those 29. This reply uses the 29 numbers in the index.

Nothing in this note is a claim that the live Mayu school already behaves this way. The code is in the repository. It is on the live school only after both of the following happen:

1. The December SQL migrations are applied to project `hwkiihonthueadbhcvfi`. Merging to `master` does not apply them. The migrations that close this assessment are `20261216120000_insa_vapt_remaining_gates.sql` and `20261216180000_insa_report_closeout.sql`, plus the earlier December authorization migrations already on `master`.
2. The edge functions on `master` are deployed. The existing “Deploy reset email functions” workflow deploys them when `master` changes.

Until those two steps are done and the same checks are repeated against the live school, the status below is **fixed in code, not yet retested on Mayu**.

Passwords, session tokens, and student records are not included here.

## What each finding is now

| # | What the assessment reported | Status in this codebase |
| --- | --- | --- |
| 1 | A student could delete learning materials and grade reports | Closed in code on `master`. Deletes of those collections are no longer allowed for a student. |
| 2 | Student lookup before login returned a name, class, and id | **Partial.** The lookup still has no session, because a parent uses it before an account exists. A match now returns only `{ok: true}`. Name, class, date of birth, and guardian fields are not returned. The same rate limit remains. |
| 3 | A discipline report could name another person as the reporter and pick its own id | Closed in code. A new case takes the reporter from the signed-in account, takes the student and class from the roster, and receives a server-chosen id. A teacher who is not on the discipline desk can file only for a class they are assigned. |
| 4 | A student could read exam questions and answer keys | Closed in code on `master`. |
| 5 | A student could download exam attachments | Closed in code. Exam attachment folders are readable by a teacher, not by a student. |
| 6 | A student could download another student’s photograph | Closed in code on `master`. |
| 7 | A section director could replace a whole learning-material record, including outside their class | Closed in code. A partial save is merged into the stored record. A teacher who is not the school admin, the librarian, or a full-access account can change a material only for a class they are assigned. |
| 8 | Welfare records were readable with a general student permission | Closed in code. Health, counseling, IEP, medication, and SEL rows are limited to the school admin, a parent, or a teacher on the student-affairs, principal, vice-principal, or full-access desk. |
| 9 | Authenticator seeds were readable, and MFA was not checked at login | **Partial.** Seeds and recovery-code hashes are copied into a table the signed-in client cannot read, and they are removed from the document the client can read. Login asks for the authenticator code only when that account already has an enrolment with `enabled: true`. Enrolments are not switched on for every admin. The two seeds that were exposed still need to be rotated by the account owners after this SQL is live. |
| 10 | Any teacher could read every parent-link request, including the medical flag | Closed in code. A parent-link row is readable by the school admin and by the parent named on that row. The medical flag is stored on a separate admin-only row and removed from the link. |
| 11 | A password-reset request could be created without knowing the student | Closed in code. The request is stored only when the student exists and the date of birth matches the roster. The response does not say which of those checks failed. |
| 12 | The generic document API did not enforce the caller’s role | Closed in code on `master` for the collections covered by the December write and read policies. |
| 13 | TLS 1.2 still offers CBC ciphers (LUCKY13) | **Not an application change.** The certificate and cipher list are on Cloudflare. Closing this needs a Cloudflare TLS setting, then a rescan. |
| 14 | School records and authenticator material stayed in the browser after logout | Closed in code. Logout clears the on-device school cache and the in-memory authenticator material. Language, the last school name, and the remembered sign-in name are kept so the next sign-in still knows which school to open. |
| 15 | Auth-account rows were readable beyond the owner | Closed in code. A person can read their own row. The school admin can read the school’s rows. A teacher can read staff rows only with human-resources, principal, vice-principal, full-access, or account-management rights. |
| 16 | Any teacher could read the full staff directory | Closed in code. The directory is the admin, or a teacher with those same leadership or human-resources rights. Everyone else sees their own row. |
| 17 | Live bus positions were readable without a transport role | Closed in code. Positions are the admin, a driver, a parent, or a teacher with a transport role. |
| 18 | Students could read staff presence, including phone numbers | Closed in code. Presence is the admin, or the person’s own row. |
| 19 | Discipline records were not limited to the teacher’s class | Closed in code on `master` for reads. Finding 3 now also fixes who is recorded as the reporter on a new case. |
| 20 | A paid learning material was readable, and pointed at a public image | Closed in code for the paywall. A student reads a row marked not free only when that student has an approved purchase. The public image host is unchanged; the row itself is no longer readable without the purchase. |
| 21 | An unauthenticated call reported that the platform PIN was configured | Closed in code. The status and load calls now require a session and do not look up the PIN. The setup screen asks for the current PIN, with a separate setup action. |
| 22 | Seven shared accounts did not all match the access sheet | **Not changed.** Sign-in itself works: accounts that were not on the shared sheet still sign in on the same school. Three of the seven shared accounts no longer match the sheet. They were not reset here, because a reset would lock the live school and the new passwords must not be written into this report. The school owner can reset those three from the admin screen after confirming which sheet INSA should use. |
| 23 | Public sign-up is enabled on the auth service | **Partial.** The project config now sets `enable_signup = false`. That file does not change the live auth project. The live switch is the Supabase Auth setting “Allow new users to sign up”, which still has to be turned off in the dashboard. Parent registration uses the admin API, so turning that switch off does not remove the parent sign-up flow. |
| 24 | A student could read another student’s grade report | Closed in code on `master`. |
| 25 | The temporary-password template was stored on the school document | Closed in code. The template is moved to an admin-only row. Login reads it on the server and does not return it. Saving the school with an empty template does not wipe a template already stored. |
| 26 | Login returned the session, the profile, and the full school document | **Partial.** The school object in the login response no longer includes password fields or the temporary-password template. The rest of the school profile is still returned, because the app opens modules, the logo, and the school name from that object. |
| 27 | The sign-in screen shows version 1.0.6 build 7 | **Left as it is.** The testers use that label. It is informational. |
| 28 | Content-Security-Policy allows inline script, eval, and any image host, and responses had no cache header | **Partial.** Image sources are limited to this site, Supabase, and the map hosts the app uses. Inline script and eval remain, because the Flutter web build needs them. JSON from the edge functions now sends `Cache-Control: no-store`. A custom logo hosted on some other site will not load until that host is added. |
| 29 | Choosing the staff tile after a teacher sign-in deleted the session | Closed in code. The app keeps the session and selects the staff or teacher home that matches the account. |

## What we are not telling you is finished

- The live school has not had `20261216120000` or `20261216180000` applied, and this build’s edge functions are not deployed until they are merged and the deploy workflow finishes.
- Finding 13 stays open until Cloudflare is changed.
- Finding 22 stays open until the owner resets the three accounts that no longer match the sheet.
- Finding 23 stays open on the live project until the Auth dashboard switch is off.
- Finding 9 does not force authenticator sign-in on accounts that have not turned it on. The exposed seeds should be rotated after the SQL is live.
- Finding 2 still accepts the lookup without a session. It no longer returns the student profile.
- Appendix C was not in the PDF, so the privacy-check and score-mismatch notes in the conclusion could not be answered line by line.

## How this was checked

The local policy suite was replayed against a throwaway database, including the new closeout checks: a student cannot read a paid material without an approved purchase, a teacher cannot read a parent-link row, the medical flag is not on that row, an authenticator row has no seed, and the temporary-password template is not on the school row. The student-lookup and discipline-reporter unit tests passed. This was not a retest of the live Mayu school.
