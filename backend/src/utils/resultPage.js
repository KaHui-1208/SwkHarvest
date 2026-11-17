// Small standalone page shown in the browser after a Stripe flow (payment),
// telling the user to go back to the app.
const escapeHtml = (value) =>
  String(value).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

const resultPage = (title, message, ok) => `<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${escapeHtml(title)}</title>
<style>
  body{margin:0;min-height:100vh;display:flex;align-items:center;justify-content:center;background:#f8fafc;
       font-family:system-ui,-apple-system,Segoe UI,Roboto,sans-serif;color:#0f172a;padding:16px;box-sizing:border-box}
  .box{background:#fff;border:1px solid #e2e8f0;border-radius:16px;padding:28px 24px;max-width:360px;text-align:center;
       box-shadow:0 8px 24px rgba(0,0,0,.06)}
  .icon{font-size:44px;line-height:1}
  h1{font-size:19px;margin:12px 0 6px;color:${ok ? '#047857' : '#b45309'}}
  p{font-size:14px;color:#475569;line-height:1.5;margin:0}
  .brand{margin-top:18px;font-size:12px;font-weight:700;color:#059669}
</style></head>
<body><div class="box"><div class="icon">${ok ? '✅' : '⚠️'}</div><h1>${escapeHtml(title)}</h1><p>${escapeHtml(message)}</p>
<div class="brand">SwkHarvest</div></div></body></html>`;

module.exports = { resultPage, escapeHtml };
