"""Convert a saved MIME page to a WebKit archive without fetching any URLs."""
import sys
import plistlib
from email import policy
from email.parser import BytesParser
from urllib.parse import urljoin

def convert(stream):
    message = BytesParser(policy=policy.default).parse(stream)
    parts = [p for p in message.walk() if not p.is_multipart()]
    main = next(p for p in parts if p.get_content_type() in ("text/html", "application/xhtml+xml"))
    base = urljoin("https://archive.invalid/", str(main.get("Content-Location", "")))
    def resource(part, url):
        entry = dict(WebResourceURL=url, WebResourceMIMEType=part.get_content_type(),
                     WebResourceData=part.get_payload(decode=True) or b"")
        if part.get_content_charset():
            entry["WebResourceTextEncodingName"] = part.get_content_charset()
        return entry
    assets = []
    for part in parts:
        if part is main:
            continue
        if part.get("Content-Location"):
            assets.append(resource(part, urljoin(base, str(part["Content-Location"]))))
        if part.get("Content-ID"):
            assets.append(resource(part, "cid:" + str(part["Content-ID"]).strip("<>")))
    return dict(WebMainResource=resource(main, base), WebSubresources=assets)

if __name__ == "__main__":
    with open(sys.argv[1], "rb") as source:
        result = convert(source)
    with open(sys.argv[2], "xb") as target:
        plistlib.dump(result, target, fmt=plistlib.FMT_BINARY)
