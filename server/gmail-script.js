/**
 * Receipt: sends its emails from inside your Google account.
 * It can only send email. It can't read any. Set up by server/setup.sh.
 */
const SECRET = "__SECRET__";

function doPost(e) {
  let request;
  try { request = JSON.parse(e.postData.contents); } catch (_) { return answer({ ok: false, error: "unreadable" }); }
  if (request.secret !== SECRET) return answer({ ok: false, error: "wrong secret" });
  if (request.check) return answer({ ok: true, left: MailApp.getRemainingDailyQuota() });
  try {
    const options = { htmlBody: request.html, name: request.name };
    if (request.replyTo) options.replyTo = request.replyTo;
    MailApp.sendEmail(request.to, request.subject, request.text, options);
    return answer({ ok: true });
  } catch (_) {
    return answer({ ok: false, error: "not sent" });
  }
}

function answer(body) {
  return ContentService.createTextOutput(JSON.stringify(body)).setMimeType(ContentService.MimeType.JSON);
}

/** Run this once from the editor if Google hasn't asked for permission yet. */
function allow() {
  MailApp.getRemainingDailyQuota();
}
