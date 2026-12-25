# Receipt's email service

Tells friends what they owe, by email or a link you send yourself, and lets both sides confirm. Also shows a bill to the whole group, so everyone can tick what they had. It runs on your own Cloudflare account and
sends through your own Gmail, or a Resend or Brevo account. The app works without it.

## Set up (once)
1. **Hosting:** a free [Cloudflare](https://dash.cloudflare.com/sign-up) account.
2. **Sending**, one of:
   - **Gmail** (simplest, no web domain): `gmail-script.js` runs in your own Google account and sends as
     you. `setup.sh` copies it and lists the clicks. It can send email but not read any.
   - [Resend](https://resend.com): for when you own a domain. Verify it there, then create an API key.
   - [Brevo](https://www.brevo.com): works without a domain, but swaps in one of its own addresses.
3. Run `server/setup.sh` and follow its steps.
4. On the iPhone: Settings > Email, paste the code, Connect.

**Why a script and not Gmail's mail server:** that needs an app password, which can also read your mail.
The script can only send.

To cut the script off, open it at script.google.com and archive its deployment, or remove its access at
[your Google account's connections](https://myaccount.google.com/connections). After changing
`gmail-script.js`, paste it again and use Deploy > Manage deployments > edit > New version, so its address
stays the same.

Brevo starts blocking servers it hasn't seen after 30 quiet days, and Cloudflare's addresses change. If
emails stop with "couldn't be sent", look at Settings > Security > Authorized IPs in Brevo.

## Updating
After changing or pulling newer server code, run `npm ci && npx wrangler deploy` in `server/`. Keys, requests
and links stay as they are. (`setup.sh` does the same, but asks its questions again.)

## How it works
`open` → payer taps "I've paid" → `claimed` → receiver taps "Yes, I got it" → `confirmed` → the app
records a payment → `done`. "Not yet" goes back to `open`. `closed` means it was settled another way or
the amount changed.

- Each email has a signed link for one person and one payment. Opening it changes nothing; only the
  buttons do, so mail scanners can't confirm by accident. Anyone the email is forwarded to can use it.
- A link can also be sent by hand (`byLink`). That person isn't emailed or reminded, and the app leaves their
  address out, until the owner emails them. Whoever has the link can use it, so send it privately.
- Reminders: every 3 days, at most 3 per step (`wrangler.jsonc`). A request never sends more than 20 emails.
- Friends can stop emails from their page; the app then can't email that address.
- Finished requests are deleted after 30 days, anything else 90 days after its last change. The stop list stays.

### Bills friends pick from
One signed link for everyone on the bill (`/b/…`): tap your name, tick your items. No script, no cookies.

- Opening it changes nothing, and its title doesn't name the bill, so a chat app's preview gives nothing away.
- Each person's answer is stored apart and replaces only their own earlier one, so two people at once both count.
- Whoever has the link sees the items and names, and can tick for someone else. That's why the app shows you the answers
  before it uses them.
- `PUT` again brings the page up to date under the same link. Items that read the same keep their ticks.
- `close` deletes the items, names and answers straight away. Only the id stays for 30 days, to say it's done. A bill
  nobody touches is deleted after 30 days too.

## API, for the app (`Authorization: Bearer APP_KEY`)
| | |
|---|---|
| `GET /v1/requests` | Unfinished requests: ids, amounts and states, no names. And open bills: ids and who ticked which |
| `PUT /v1/requests/:id` | Ask. The same id twice sends one email; with `byLink`, none |
| `POST /v1/requests/:id/link` | The page of whoever acts next. 410 when nothing is left to do |
| `POST /v1/requests/:id/…` | `claim`, `confirm`, `reject`, `remind`, `recorded`, `close` |
| `PUT /v1/bills/:id` | Put a bill's page online or bring it up to date. Answers with its link |
| `POST /v1/bills/:id/close` | The answers were used, or aren't wanted |
| `DELETE /v1/requests` | Delete everything, bills too |

## Develop
`npm run check` (types) and `npm test` (runs the real service with stand-in email providers; sends nothing).
