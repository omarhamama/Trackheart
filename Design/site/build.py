#!/usr/bin/env python3
"""Makes the website in docs/: one page per language, and the sitemap.

page.html is the page in English. languages.json has the other languages and each page's search text.
The preview pictures (og.png) are drawn from preview.html and are not made here.
"""
import html
import json
import re
from pathlib import Path

HERE = Path(__file__).parent
DOCS = HERE.parent.parent / "docs"
SITE = "https://trackheart.github.io/"
REPO = "https://github.com/omarhamama/Trackheart"
# The links at the bottom of each page: name, address, icon on a 24 x 24 grid.
SOCIAL = [
    (
        "Facebook",
        "https://www.facebook.com/profile.php?id=61597902232674",
        "M24 12.073c0-6.627-5.373-12-12-12s-12 5.373-12 12c0 5.99 4.388 10.954 10.125 11.854v-8.385H7.078v-3.47h3.047V9.43"
        "c0-3.007 1.792-4.669 4.533-4.669 1.312 0 2.686.235 2.686.235v2.953H15.83c-1.491 0-1.956.925-1.956 1.874v2.25h3.328"
        "l-.532 3.47h-2.796v8.385C19.612 23.027 24 18.062 24 12.073z",
    ),
    (
        "YouTube",
        "https://www.youtube.com/@Trackheart",
        "M23.498 6.186a3.016 3.016 0 0 0-2.122-2.136C19.505 3.545 12 3.545 12 3.545s-7.505 0-9.377.505A3.017 3.017 0 0 0"
        " .502 6.186C0 8.07 0 12 0 12s0 3.93.502 5.814a3.016 3.016 0 0 0 2.122 2.136c1.871.505 9.376.505 9.376.505s7.505 0"
        " 9.377-.505a3.015 3.015 0 0 0 2.122-2.136C24 15.93 24 12 24 12s0-3.93-.502-5.814zM9.545 15.568V8.432L15.818 12l-6.273 3.568z",
    ),
]
LANGS = json.loads((HERE / "languages.json").read_text())
PAGE = (HERE / "page.html").read_text()


def url(lang):
    return SITE if lang == "en" else f"{SITE}{lang}/"


# The front page sends a first-time visitor to their own language. Coming from another page here
# means they chose English, so they stay.
WELCOME = """<script>
{const l=%s;let k;try{k=localStorage.getItem('trackheart-lang')}catch{}
k??=navigator.languages.map(x=>x.slice(0,2)).find(x=>x==='en'||l.includes(x));
if(l.includes(k)&&!document.referrer.startsWith(location.origin+'/'))location.replace(k+'/'+location.hash)}
</script>
""" % json.dumps([k for k in LANGS if k != "en"])


def head(lang, up):
    d = LANGS[lang]
    title, description, alt = (html.escape(d[k]) for k in ("title", "description", "alt"))
    image = url(lang) + "og.png"
    facts = {
        "@context": "https://schema.org",
        "@type": "SoftwareApplication",
        "name": "Trackheart",
        "description": d["description"],
        "url": url(lang),
        "image": image,
        "applicationCategory": "UtilitiesApplication",
        "operatingSystem": "macOS 15 or later",
        "downloadUrl": f"{REPO}/releases/latest/download/Trackheart.dmg",
        "license": "https://polyformproject.org/licenses/noncommercial/1.0.0",
        "inLanguage": list(LANGS),
        "isAccessibleForFree": True,
        "offers": {"@type": "Offer", "price": "0", "priceCurrency": "USD"},
        "author": {"@type": "Person", "name": "Omar Hamama", "url": "https://github.com/omarhamama"},
        "sameAs": [REPO, *(address for _, address, _ in SOCIAL)],
    }
    lines = [
        f"<title>{title}</title>",
        '<meta name="viewport" content="width=device-width, initial-scale=1">',
        f'<meta name="description" content="{description}">',
        '<meta name="author" content="Omar Hamama">',
        '<meta name="theme-color" content="#d91a38">',
        f'<link rel="canonical" href="{url(lang)}">',
        *(f'<link rel="alternate" hreflang="{k}" href="{url(k)}">' for k in LANGS),
        f'<link rel="alternate" hreflang="x-default" href="{SITE}">',
        f'<link rel="icon" href="{up}logo.svg" type="image/svg+xml">',
        f'<link rel="apple-touch-icon" href="{up}apple-touch-icon.png">',
        '<meta property="og:type" content="website">',
        '<meta property="og:site_name" content="Trackheart">',
        f'<meta property="og:title" content="{title}">',
        f'<meta property="og:description" content="{description}">',
        f'<meta property="og:url" content="{url(lang)}">',
        f'<meta property="og:image" content="{image}">',
        '<meta property="og:image:type" content="image/png">',
        '<meta property="og:image:width" content="1200">',
        '<meta property="og:image:height" content="630">',
        f'<meta property="og:image:alt" content="{alt}">',
        f'<meta property="og:locale" content="{d["locale"]}">',
        *(f'<meta property="og:locale:alternate" content="{v["locale"]}">' for k, v in LANGS.items() if k != lang),
        '<meta name="twitter:card" content="summary_large_image">',
        f'<meta name="twitter:title" content="{title}">',
        f'<meta name="twitter:description" content="{description}">',
        f'<meta name="twitter:image" content="{image}">',
        f'<meta name="twitter:image:alt" content="{alt}">',
        f'<script type="application/ld+json">{json.dumps(facts, ensure_ascii=False)}</script>',
    ]
    return "\n".join(lines) + "\n" + (WELCOME if lang == "en" else "")


def page(lang):
    d, up = LANGS[lang], "" if lang == "en" else "../"
    words = d["words"]

    def link(k):
        return (up or "./") if k == "en" else f"{up}{k}/"

    def text(m):
        key = m[2]
        if lang == "en":
            return f"<{m[1]}>{m[3]}<"
        return f"<{m[1]}>{html.escape(words[key], quote=False)}<"

    s = re.sub(r'<([^<>]*?) data-t="(\w+)">([^<]*)<', text, PAGE)
    assert "data-t=" not in s
    options = "".join(
        f'<option value="{link(k)}" lang="{k}"{" selected" if k == lang else ""}>{v["name"]}</option>'
        for k, v in LANGS.items()
    )
    talk = "".join(
        f'<a href="{link(k)}#languages" hreflang="{k}" lang="{k}"{" aria-current=page" if k == lang else ""}>'
        f'{v["words"]["reading"]}<span>{v["name"]}</span></a>'
        for k, v in LANGS.items()
    )
    social = "".join(
        f'<a href="{address}" rel="me"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="{icon}"/></svg>{name}</a>'
        for name, address, icon in SOCIAL
    )
    for old, new in {
        '<html lang="en" dir="ltr">': f'<html lang="{lang}" dir="{"rtl" if lang == "ar" else "ltr"}">',
        "<!-- head -->\n": head(lang, up),
        'aria-label="Language"': f'aria-label="{d["label"]}"',
        "<!-- options -->": options,
        "<!-- talk -->": talk,
        "<!-- social -->": social,
        "Trackheart: 72 BPM": f'Trackheart: 72 {words["bpm"]}',
        "/* words */": json.dumps({k: words[k] for k in ("bpm", "s", "x")}, ensure_ascii=False),
    }.items():
        assert s.count(old) == 1, old
        s = s.replace(old, new)
    return s.replace("<!DOCTYPE html>\n", "<!DOCTYPE html>\n<!-- Made by Design/site/build.py. Edit page.html there. -->\n", 1)


for lang in LANGS:
    folder = DOCS if lang == "en" else DOCS / lang
    folder.mkdir(exist_ok=True)
    (folder / "index.html").write_text(page(lang))

links = "".join(f'<xhtml:link rel="alternate" hreflang="{k}" href="{url(k)}"/>' for k in LANGS)
links += f'<xhtml:link rel="alternate" hreflang="x-default" href="{SITE}"/>'
(DOCS / "sitemap.xml").write_text(
    '<?xml version="1.0" encoding="UTF-8"?>\n'
    '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">\n'
    + "".join(f"<url><loc>{url(k)}</loc>{links}</url>\n" for k in LANGS)
    + "</urlset>\n"
)
print("docs/:", ", ".join(LANGS))
