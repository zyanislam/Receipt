# Receipt's email service

Emails friends what they owe and lets both sides confirm. It runs on your own Cloudflare account and
sends through your own Gmail, or a Resend or Brevo account. The app works without it.

## Set up (once)
1. **Hosting:** a free [Cloudflare](https://dash.cloudflare.com/sign-up) account.
2. **Sending**, one of:
   - **Gmail** (simplest, no web domain): turn on
     [2-Step Verification](https://myaccount.google.com/security), then make an
     [app password](https://myaccount.google.com/apppasswords). Emails come from your own address and
     show up in your Sent folder.
   - [Resend](https://resend.com): for when you own a domain. Verify it there, then create an API key.
   - [Brevo](https://www.brevo.com): works without a domain, but swaps in one of its own addresses.
3. Run `server/setup.sh` and answer its two questions.
4. On the iPhone: Settings > Email, paste the code, Connect.

A Gmail app password can read and send mail as you, so it's kept only as a Cloudflare secret, never in this
folder. Delete it on the app passwords page to cut the service off at any time. Changing your Google
password deletes it too; then make a new one and run the script again. A separate Gmail account just for
this works as well.

Brevo starts blocking servers it hasn't seen after 30 quiet days, and Cloudflare's addresses change. If
emails stop with "couldn't be sent", look at Settings > Security > Authorized IPs in Brevo.

## How it works
`open` → payer taps "I've paid" → `claimed` → receiver taps "Yes, I got it" → `confirmed` → the app
records a payment → `done`. "Not yet" goes back to `open`. `closed` means it was settled another way or
the amount changed.

- Each email has a signed link for one person and one payment. Opening it changes nothing; only the
  buttons do, so mail scanners can't confirm by accident. Anyone the email is forwarded to can use it.
- Reminders: every 3 days, at most 3 per step (`wrangler.jsonc`). A request never sends more than 20 emails.
- Friends can stop emails from their page; the app then can't email that address.
- Finished requests are deleted after 30 days, anything else 90 days after its last change. The stop list stays.

## API, for the app (`Authorization: Bearer APP_KEY`)
| | |
|---|---|
| `GET /v1/requests` | Unfinished requests: ids, amounts and states, no names |
| `PUT /v1/requests/:id` | Ask. The same id twice sends one email |
| `POST /v1/requests/:id/…` | `claim`, `confirm`, `reject`, `remind`, `recorded`, `close` |
| `DELETE /v1/requests` | Delete everything |

## Develop
`npm run check` (types) and `npm test` (runs the real service with stand-in email providers; sends nothing).
