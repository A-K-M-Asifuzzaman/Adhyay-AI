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

## 4. H-01B real-provider results (10 Dec 2026, application approved for testing)

**State:** AppLink approved the account and `APP_019307` ("AdhyayAI") for testing on 10 Dec 2026 (admin remark: approved for AppQuest 2.0); Active Production is requested separately. The API key is kept only in the private credential file (mode 600, outside Git). Phone numbers are masked below.

**Callback server:** restarted with the application ID and key loaded (`scripts/run_applink_edge.sh`; sending **off**; daily MT cap 20). The quick-tunnel URL registered in the portal is unchanged and reachable; the edge answers only the token-guarded callback paths.

| Time (UTC) | Request | Result |
|---|---|---|
| 07:3x | `POST /subscription/query-base` (read-only) | HTTP 200, `S1000`, 133 ms, `baseSize` 0. Key and application ID accepted; this host's IP is allowed (no `E1303`). |
| 07:46:10 | `POST /subscription/query-base` | HTTP 200, `S1000`, 125 ms, `baseSize` 0 |
| 07:46:26 | `POST /subscription/getSubscriberChargingInfo` for the owner's test number (`tel:8801•••••0722`) | HTTP 200, `E1951` "Format of the address is invalid Or User Already UnRegistered", 58 ms. The app uses mobile-number masking, so a plain number may not be addressable; either way the number is not registered. |

**Handset (owner's report):**
- `adhyay HELP` to 21213: AppLink recognised AdhyayAI and replied that the number must register first. The MO was not forwarded to the application (expected for an unregistered number).
- `START adhyay` to 21213: AppLink replied "An error occurred while processing your registration request sent to AdhyayAI. Please resend START adhyay to 21213. You will not be charged for the previous message."

**Application side during those attempts:** no request from AppLink reached the API (request log), the callback database holds 0 events and 0 subscribers, and the tunnel logged no origin error.

**Defect found and fixed (`5feb9da`):** the edge answered any request outside the four callback paths with 404 *before* the API's request log, so a provider call on an unexpected path or method was indistinguishable from no call. Rejections are now logged with the token redacted (`test_applink_edge.py`).

**Not yet verified on the real network:** subscriber registration, inbound SMS reaching the application, outbound replies, delivery reports, Bangla, STOP/START, USSD (no USSD code is provisioned). Nothing here is claimed until a real test passes.

### Support escalation (to send from the owner's account)

> **To:** AppLink support · **Application:** APP_019307 (AdhyayAI) · **Existing cases:** 2026120939000073, 2026120939000082
>
> Our application was approved for testing on 10 Dec 2026. Subscriber registration fails for our whitelisted Banglalink test number:
>
> - SMS `START adhyay` to 21213 returns: "An error occurred while processing your registration request sent to AdhyayAI. Please resend START adhyay to 21213…" (10 Dec 2026, about 13:30 BST; repeated at <time of retry> BST).
> - `POST https://api.applink.com.bd/subscription/query-base` from our allowed host returns `S1000`, `baseSize` 0, so our credentials and host address are accepted.
> - `getSubscriberChargingInfo` for the number returns `E1951` (address invalid or user unregistered). The application has mobile-number masking enabled.
> - Our subscription notification URL and SMS receive URL are reachable over HTTPS and answer `{"statusCode":"S1000","statusDetail":"Success"}`; during both attempts no request from AppLink reached them (we log every request, including rejected paths, since the second attempt).
>
> Could you check why registration fails for this application in testing (subscription configuration, whitelist matching with number masking, or the platform side), and confirm whether a free (no charging) subscription is supported in Limited Production? We also need a USSD keyword under service code 213; every keyword we tried in the portal was refused.

### Active Production request (after the test passes; to devsupport@applink.com)

> **Subject:** Active Production request: APP_019307 (AdhyayAI), AppQuest 2.0
>
> AdhyayAI is a free learning service for Class 6–10 learners: SMS quizzes with instant feedback, scores and short answers from the textbook, with no charging and no advertising content. It was approved for testing on 10 Dec 2026. Testing with our whitelisted number covered registration, HELP, subject selection, quiz, grading, score, questions, account linking, Bangla, STOP/START and delivery reports (results attached, numbers masked). Our callback host is HTTPS with token-guarded URLs; outbound messages are rate-limited per subscriber and per day. Please move APP_019307 to Active Production with SMS and subscription charging free, and allocate a USSD keyword under 213 if available.
