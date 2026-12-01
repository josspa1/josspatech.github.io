/**
 * Generate /v/<code>/index.html doorways from data/video-short-links.json
 * Pattern mirrors /cw — beacon hop then redirect with utm_campaign = code.
 */
import fs from "fs";
import path from "path";
import { fileURLToPath } from "url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const reg = JSON.parse(fs.readFileSync(path.join(root, "data", "video-short-links.json"), "utf8"));

function doorHtml(link) {
  const code = link.code;
  const targetPath = link.target.startsWith("/") ? link.target : "/" + link.target;
  const dest =
    targetPath +
    (targetPath.includes("?") ? "&" : "?") +
    `utm_source=video&utm_medium=social&utm_campaign=${encodeURIComponent(link.campaign || code)}`;
  return `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>JosspaTech</title>
<meta name="robots" content="noindex">
<link rel="canonical" href="${dest}">
<script>
(function () {
  var dest = ${JSON.stringify(dest)};
  var code = ${JSON.stringify(code)};
  var ref = document.referrer || '';
  var host = '';
  try { host = ref ? new URL(ref).hostname : ''; } catch (e) {}
  var body = JSON.stringify({
    page: '/v/' + code,
    referrer_host: (host || '').slice(0, 120),
    referrer_raw: ('utm:video|social|' + code + ' | ' + ref).slice(0, 500),
    user_agent: (navigator.userAgent || '').slice(0, 300),
    session_id: Math.random().toString(36).slice(2, 10),
    source: 'video'
  });
  try {
    navigator.sendBeacon(
      'https://josspatech.pockethost.io/api/collections/_site_visits/records',
      new Blob([body], { type: 'text/plain;charset=UTF-8' })
    );
  } catch (e) {}
  location.replace(dest);
})();
</script>
</head>
<body>
<p><a href="${dest}">Continue</a></p>
</body>
</html>
`;
}

for (const link of reg.links || []) {
  const dir = path.join(root, "v", link.code);
  fs.mkdirSync(dir, { recursive: true });
  fs.writeFileSync(path.join(dir, "index.html"), doorHtml(link), "utf8");
  console.log("wrote /v/" + link.code + "/");
}
