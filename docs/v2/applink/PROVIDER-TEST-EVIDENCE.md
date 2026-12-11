# Provider test evidence

**Status: no real AppLink request has been made.** The account has no application, so there is no `applicationId`, API key or short code. What follows is everything verified so far, kept separate from what still needs the real network.

## 1. Provider contract (read 10 Dec 2026)

| Source | Facts used |
|---|---|
| [docs/sms](https://dev.applink.com.bd/docs/sms) | `POST https://api.applink.com.bd/sms/send` with `version`, `applicationId`, `password`, `message`, `destinationAddresses` (array of `tel:` addresses) and `deliveryStatusRequest`. The response carries `requestId`, `destinationResponses[].messageId` and `statusCode`. The MO body is `version, applicationId, sourceAddress, message, requestId, encoding`. The delivery report is `destinationAddress, timeStamp, requestId, deliveryStatus`, and the callback answer is `{"statusCode":"S1000","statusDetail":"Success"}`. |
| [docs/ussd](https://dev.applink.com.bd/docs/ussd) | `POST /ussd/send` with `sessionId`, `ussdOperation` (`mt-cont`/`mt-fin`), `destinationAddress` and `encoding: "440"` (plain ASCII). The receive body adds `requestId`, `sessionId`, `ussdOperation` (`mo-init`/`mo-cont`), `sourceAddress` and `vlrAddress`. |
| [docs/authentication](https://dev.applink.com.bd/docs/authentication) | Credentials go in the JSON body. Requests come only from provisioned IPs (`E1303`). Read `statusCode`, not the HTTP status. |
| [docs/status-codes](https://dev.applink.com.bd/docs/status-codes) | `S1000`; `E1313` authentication; `E1325` address format; `E1343` number not whitelisted; `E1318`/`E1319` rate limits; `E1601`/`E1603` system errors. |
| AppLink's official coding-agent skill ([GitHub](https://github.com/hSenidMobileCPaaS/Applink-as-a-Skill)) | Read as reference only; **not copied into this repository** (its licence forbids redistribution). Points used: no published sandbox host (Limited Production with whitelisted numbers is the test environment); callbacks are unsigned; deduplicate on `requestId`; acknowledge first, work after. |

Gaps in the published docs:
- no callback signature;
- no Bangla/Unicode statement for SMS;
- no numeric maximum SMS length;
- no per-message developer tariff.

These are listed as questions for support in the [provisioning guide](PROVISIONING-GUIDE.md).

## 2. Account state (portal, read-only, owner signed in, 10 Dec 2026)

- *API Apps*: "You haven't created any applications."
- The **Create your first App** form was opened to read its fields, then closed without saving. No draft was created; the list still shows no application.
- Nothing was changed in the portal. No credentials were seen or copied. Account identifiers are not reproduced here.

## 2b. Provisioning done on 10 Dec 2026 (owner's go-ahead: "full freedom")

- **Callback host:** the API runs on this Mac behind `scripts/applink_edge.py`, which answers only the four token-guarded callback paths (everything else 404), and is published by a Cloudflare quick tunnel (`*.trycloudflare.com`, valid HTTPS).
  - Verified from the internet: all four callbacks return `{"statusCode":"S1000","statusDetail":"Success"}`; `/v1/...` and other paths return 404.
  - The URL is temporary: it changes if the tunnel or the Mac restarts, and the portal must then be updated.
- **Application form**, filled in the portal:
  - **Details:** name `AdhyayAI` (the portal allows 4–9 characters); allowed host = this connection's public IP; one whitelisted test number.
  - **Services:** SMS. Subscription is required together with SMS.
  - **SMS:** receive and delivery-report URLs; default sender "Adhyay"; **short code 21213, keyword `adhyay`** (lowercase only); MO and MT charging off; platform-set rates of 5 per second and 20,000 per day.
  - **Subscription:** notification URL; welcome and leave messages; charging off.
- **USSD: not included.** Service code 213 was offered, but the portal refused every 3-digit keyword tried ("not available for the shortcode"). Ask AppLink support to allocate one.
- **Advertisements:** the switch could not be turned off (fixed at YES by the platform).
- **Submission:** "Send for approval" was **not pressed** by the agent; the permission system reserves that irreversible step for the owner. The form was left open, fully filled.
- **Submitted:** the owner added a Banglalink test number to the whitelist and pressed **Send for approval** (10 Dec 2026, owner's report).
  - The portal logged the session out on reload, so the status (expected: Pending Approval) has not been read back yet.
  - No AppLink callback has arrived yet; only the agent's own reachability check is logged.

## 3. Local verification (no network)

| Check | Result |
|---|---|
| `services/api/tests/test_applink.py` (13 tests) | Pass. Inbound payloads are the documented examples. Every outbound request is checked against the documented shape: credentials in the body, `destinationAddresses` as an array, `tel:880…`, `encoding: "440"`, ASCII USSD screens of at most 160 characters. |
| Duplicates | Repeated `requestId`: processed once (SMS and USSD). |
| STOP / START | Silence after STOP; START restores. |
| Delivery reports | `accepted` stays distinct from `DELIVERED`; SMPP spellings are normalised; unknown `requestId` is acknowledged and ignored. |
| Provider errors | `E1603` is recorded as a transient error, `E1343` as rejected, a timeout as unknown. **None is resent** (one call each). |
| Sending switched off | Replies are recorded as `not_sent`. Nothing is faked as sent. |
| Account isolation | Learner B sees none of A's linked phone or history. Used or wrong link codes are refused. |
| Processing failure | One short apology; never silence (opted-out numbers excepted). |
| [Local contract transcript](local-contract-transcript.md) | The real 140-question bank and grader over SMS (English and Bangla) and USSD. Run in a transaction that is rolled back. It found three faults, all fixed in `2d60b67`: `ASK` read a missing field; USSD reused the SMS conversation's Bangla subject; a failure produced no reply. |
| App | [Connect screen](screens/) in its real current state ("not available yet"; codes "not assigned yet"), in English/light and Bangla/dark. |

## Bounded real-provider test proposal

This runs once the app is in **Limited Production**. It needs:
- the deployment approved;
- credentials in the server environment;
- `ADHYAY_APPLINK_SEND=on` and `ADHYAY_APPLINK_DAILY_MT_LIMIT=40`;
- the application's charging set to free.

| Step | From one whitelisted test number | Requests |
|---|---|---|
| SMS | `HELP`, `SUBJECT`, `SUBJECT 1`, `QUIZ`, an answer, `NEXT`, an answer, `SCORE`, `ASK What is condensation?`, `LINK <code>`, `STOP`, `START` | 12 MO; ≤ 12 MT (≤ 36 parts at 3 parts each); ≤ 12 delivery reports |
| Bangla | `LANG BN`, `SUBJECT 1`, `QUIZ`, an answer | 4 MO; ≤ 4 MT (records whether Bangla arrives intact) |
| USSD (if provisioned) | One session: menu, subject, question, answer, exit | ≤ 6 keypresses; ≤ 6 `/ussd/send` |
| **Total ceiling** | | **16 MO, 16 MT SMS, 6 USSD sends; stop on the first unexpected `statusCode`, with no retries** |

**Evidence to record:**
- each `statusCode`;
- `requestId`s, in redacted form;
- delivery statuses;
- handset screenshots with the number masked;
- whether Bangla displays correctly;
- latency from SMS to reply.

Any money cost of the test goes to the owner in chat, not in this repository.
