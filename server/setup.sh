#!/bin/zsh
# Puts the email service online, or updates it. Safe to run again: links already emailed keep working.
# The app's key is made here and kept in this Mac's Keychain; the email key goes straight to Cloudflare.
set -euo pipefail
cd "$(dirname "$0")"
export WRANGLER_SEND_METRICS=false

command -v node >/dev/null || { echo "Install Node.js first: https://nodejs.org"; exit 1; }
npm ci --silent
npx wrangler whoami 2>/dev/null | grep -q "logged in" || npx wrangler login

echo
echo "Emails are sent from your own Gmail (or an address verified with Resend or Brevo)."
read -r "from?Address: "
echo
echo "Now its key. For Gmail that's an app password, not your normal password:"
echo "  1. Turn on 2-Step Verification: https://myaccount.google.com/security"
echo "  2. Make an app password named Receipt: https://myaccount.google.com/apppasswords"
echo "Paste it here. It won't show as you paste."
read -rs "mail_key?Key: "; echo
[[ "$from" == *@*.* ]] || { echo "That isn't an email address."; exit 1; }
if [[ "$mail_key" != xkeysib-* && "$mail_key" != re_* ]]; then
  mail_key="${mail_key//[[:space:]]/}"
  [[ "$mail_key" =~ '^[a-zA-Z]{16}$' ]] || { echo "That isn't a Gmail app password (16 letters), or a Resend or Brevo key."; exit 1; }
  is_gmail=1
fi

service="receipt-mail-app-key"
if ! app_key="$(security find-generic-password -s "$service" -w 2>/dev/null)"; then
  app_key="$(openssl rand -hex 32)"
  security add-generic-password -s "$service" -a "$USER" -w "$app_key"
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
chmod 700 "$work"
if [[ -n "${is_gmail:-}" ]]; then
  # Signs in without sending anything, so a typo shows up now and not in the app.
  printf 'user = "%s:%s"\n' "$from" "$mail_key" > "$work/gmail"
  code=0
  curl -s --max-time 30 -K "$work/gmail" --url "smtps://smtp.gmail.com:465" -X NOOP -o /dev/null || code=$?
  if [[ $code == 67 ]]; then
    echo "Gmail didn't accept that address and app password. Check both and run this again."
    exit 1
  elif [[ $code != 0 ]]; then
    echo "Couldn't check with Gmail (curl error $code). Check your connection and run this again."
    exit 1
  fi
  echo "Gmail accepted it."
fi

APP_KEY="$app_key" MAIL_KEY="$mail_key" MAIL_FROM="$from" node -e '
  const { APP_KEY, MAIL_KEY, MAIL_FROM } = process.env;
  require("fs").writeFileSync(process.argv[1], JSON.stringify({ APP_KEY, MAIL_KEY, MAIL_FROM }), { mode: 0o600 });' "$work/secrets.json"

WRANGLER_OUTPUT_FILE_PATH="$work/output.ndjson" npx wrangler deploy --secrets-file "$work/secrets.json"

url="$(node -e '
  const lines = require("fs").readFileSync(process.argv[1], "utf8").trim().split("\n").map((l) => JSON.parse(l));
  const targets = lines.filter((l) => l.type === "deploy").flatMap((l) => l.targets ?? []);
  const found = targets.find((t) => t.includes(".workers.dev"));
  if (found) console.log(new URL(found.startsWith("http") ? found : `https://${found}`).origin);' "$work/output.ndjson")"
[[ -n "$url" ]] || { echo "It's online, but its address wasn't found. Look for it at https://dash.cloudflare.com."; exit 1; }

echo "Waiting for $url to answer (a new address can take a few minutes)…"
printf 'header = "Authorization: Bearer %s"\n' "$app_key" > "$work/curl"
for try in {1..60}; do
  if curl -sf --max-time 10 -K "$work/curl" -o /dev/null "$url/v1/requests"; then
    printf '%s#%s' "$url" "$app_key" | pbcopy
    echo
    echo "Done. The connection code is on your clipboard."
    echo "On your iPhone: Receipt > Settings > Email, paste it, and tap Connect."
    echo "Treat the code like a password: anyone with it can send emails as you."
    exit 0
  fi
  sleep 5
done
echo "It's online but isn't answering yet. Wait a few minutes and run this again."
exit 1
