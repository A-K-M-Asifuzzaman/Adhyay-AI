# AppLink provisioning guide (owner actions)

These are the steps that turn the built integration into a working Banglalink service.

**Sources:**
- the official docs: [provisioning](https://dev.applink.com.bd/docs/provisioning), [authentication](https://dev.applink.com.bd/docs/authentication) and [SMS](https://dev.applink.com.bd/docs/sms) / [USSD](https://dev.applink.com.bd/docs/ussd), read 10 December 2026;
- the portal itself, read-only, with the owner signed in, 10 December 2026.

## Where the account stands (10 Dec 2026)

- **Account:** the owner's account signs in to `user.applink.com.bd`.
- **Applications:** *API Apps* says **"You haven't created any applications."** So there is:
  - no `applicationId`;
  - no API key;
  - no short code, keyword or USSD code;
  - no approval state.
- **First "API Apps" click:** it redirected with `user_id=null` and logged the session out. The second sign-in worked. If it happens again, check that the profile is complete: organisation and reconciliation (bank) details, from the dashboard's **Complete** button.

## Update (10 Dec 2026): what the portal actually required

- **Name:** 4–9 characters (`AdhyayAI`).
- **SMS:** short code 21213 is preset; the keyword must be lowercase (`adhyay`).
- **Subscription:** required with SMS (notification URL, welcome and leave messages).
- **USSD:** service code 213, but every keyword tried was refused; needs AppLink support.

Learners therefore text **`adhyay <COMMAND>` to 21213**, for example `adhyay QUIZ`.

## Before creating the app

1. **A public HTTPS callback host:** the [callback deployment guide](CALLBACK-DEPLOYMENT-GUIDE.md). AppLink pushes MO SMS, delivery reports and USSD keypresses to it, and `localhost` cannot be registered.
2. **The static egress IP of the server that calls AppLink.** The portal field is **Allowed Host Address(es)**. Requests from any other IP fail with `E1303`. A home connection with a changing IP will not work. Use the server that runs the API, and check its IP on that server.
3. **A callback token:** `python -c "import secrets;print(secrets.token_urlsafe(32))"`. Keep it private; it goes in the callback URLs and in the server's environment, never in Git.

## Create the application (portal: API Apps → Create your first App)

**Step 1: Details → Basic** (the fields seen on 10 Dec):

| Field | Value for Adhyay |
|---|---|
| Application Name | Adhyay Connect |
| Application Description | Free textbook practice by SMS and USSD for Class 6 learners: quizzes from self-authored demonstration books, instant feedback with the book page, scores, and questions answered from the book. No charge. |
| Allowed Host Address(es) | The server's static egress IP |
| Whitelisted Numbers | The team's own test numbers only (Limited Production allows only these) |
| Blacklisted Numbers | — |

**Step 1: Details → Advanced** (the fields seen on 10 Dec):

| Field | Value for Adhyay |
|---|---|
| Automatic Content Governance | Leave as offered |
| Advertisements | **No** (Adhyay sends no advertising) |
| Mobile Number Masking | **Yes**: Adhyay works with masked numbers; it needs only a stable address per subscriber |
| Application Start Time | Now |
| Automatic application expiration | No |

**Step 2: Services.** Select **SMS**, then **USSD** if it is offered. Subscription and CaaS are not needed: there is no charging. Per the published walkthrough, each API has common, configuration and charging pages:

| Setting | Value |
|---|---|
| SMS MO (receive) URL | `https://<host>/applink/<token>/sms/receive` |
| SMS delivery report URL | `https://<host>/applink/<token>/sms/report` |
| Mobile-originated SMS | Enabled |
| Short code / keyword | As offered by the portal (the docs' example is a shortcode plus a keyword). Record both. |
| USSD URL | `https://<host>/applink/<token>/ussd/receive` |
| Charging (SMS and USSD) | **Free / no charge** |

Then submit for approval.

## After approval (Limited Production)

1. **Credentials:** the `applicationId` (APP_xxxxxx) appears on the portal, and the API key arrives by email. Put both in `/etc/adhyay/applink.env` on the server only (mode 600), never in chat, Git or the app.
2. **Assigned codes:** set `ADHYAY_APPLINK_SHORT_CODE`, `_SMS_KEYWORD` and `_USSD_CODE` to the values the portal shows. The app then displays them.
3. **Test:** run the bounded test in [PROVIDER-TEST-EVIDENCE.md](PROVIDER-TEST-EVIDENCE.md#bounded-real-provider-test-proposal) from a whitelisted number. Keep `ADHYAY_APPLINK_SEND=on` only for that window, with `ADHYAY_APPLINK_DAILY_MT_LIMIT` low.
4. **Full Production:** request it only after the test passes. AppQuest's post-shortlist rules expect live APIs and an app submitted for approval.

## Questions to put to AppLink support (support@applink.com.bd)

- **Egress IP ranges** for callbacks, so the edge can restrict them.
- **Bangla (UCS-2) SMS:** is it supported with `encoding: "0"`, and what is the maximum message length (`E1334`)?
- **Free tier:** whether MT SMS and USSD sessions for a free educational app cost the developer anything in Limited Production.
- **Sandbox:** whether the AppQuest onboarding kit's "sandbox access" is a separate host or Limited Production with whitelisted numbers.
