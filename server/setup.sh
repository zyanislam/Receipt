#!/bin/zsh
# Puts the email service online, or updates it. Safe to run again: links already emailed keep working.
# Its keys are made here and kept in this Mac's Keychain; Cloudflare gets them as secrets.
set -euo pipefail
cd "$(dirname "$0")"
export WRANGLER_SEND_METRICS=false

command -v node >/dev/null || { echo "Install Node.js first: https://nodejs.org"; exit 1; }
npm ci --silent
npx wrangler whoami 2>/dev/null | grep -q "logged in" || npx wrangler login

# A random key kept in this Mac's Keychain, made the first time it's needed.
keychain_key() {
  local key
  if ! key="$(security find-generic-password -s "$1" -w 2>/dev/null)"; then
    key="$(openssl rand -hex 32)"
    security add-generic-password -s "$1" -a "$USER" -w "$key"
  fi
  printf '%s' "$key"
}

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
chmod 700 "$work"

script_secret="$(keychain_key receipt-mail-script-key)"
sed "s/__SECRET__/$script_secret/" gmail-script.js | pbcopy

echo
echo "Emails are sent by a small script in your own Google account. It's on your clipboard now."
echo "  1. Open https://script.new and sign in with the Gmail account to send from."
echo "  2. Delete what's there, paste, and save (Cmd-S). Name it Receipt."
echo "  3. Deploy > New deployment > the gear > Web app."
echo "     Execute as: Me.  Who has access: Anyone.  Then Deploy."
echo "  4. Authorize access. Google warns that it hasn't checked the app, because it's your own:"
echo "     Advanced > Go to Receipt. It asks only to send email as you."
echo "  5. Copy the Web app URL. It ends in /exec."
echo "(Or give a Resend or Brevo API key instead.)"
echo
read -r "from?Your Gmail address: "
read -r "name?The name your normal emails show (Gmail > Settings > Accounts > Send mail as): "
read -r "mail_key?Web app URL: "
[[ "$from" == *@*.* ]] || { echo "That isn't an email address."; exit 1; }
if [[ "$mail_key" != xkeysib-* && "$mail_key" != re_* ]]; then
  mail_key="${mail_key//[[:space:]]/}"
  [[ "$mail_key" == https://script.google.com/*/exec ]] || { echo "That isn't a Web app URL. It starts with https://script.google.com and ends in /exec."; exit 1; }
  # Checks the script answers, without sending anything.
  printf '{"secret":"%s","check":true}' "$script_secret" > "$work/check.json"
  reply="$(curl -sL --max-time 40 -H 'Content-Type: application/json' --data @"$work/check.json" "$mail_key" || true)"
  case "$reply" in
    *'"ok":true'*) echo "The script answers, and may send email." ;;
    *'wrong secret'*) echo "The script answers, but it's an older copy. Paste the new one, then Deploy > Manage deployments > edit > New version."; exit 1 ;;
    *) echo "The script didn't answer. Check that access is set to Anyone and that you authorized it, then run this again."; exit 1 ;;
  esac
  mail_key="$mail_key#$script_secret"
fi

app_key="$(keychain_key receipt-mail-app-key)"

APP_KEY="$app_key" MAIL_KEY="$mail_key" MAIL_FROM="$from" MAIL_NAME="$name" node -e '
  const { APP_KEY, MAIL_KEY, MAIL_FROM, MAIL_NAME } = process.env;
  require("fs").writeFileSync(process.argv[1], JSON.stringify({ APP_KEY, MAIL_KEY, MAIL_FROM, MAIL_NAME }), { mode: 0o600 });' "$work/secrets.json"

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
