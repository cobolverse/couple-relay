#!/usr/bin/env python3
"""Check that the paste-in prompts in README.md and site/index.html match.

The README is the source of truth. Each prompt there follows a
`<!-- prompt:NAME -->` marker as a fenced ```text block; the site has the
same text, HTML-escaped, in `<pre ... id="prompt-NAME"><code>...</code></pre>`.
"""
import html
import re
import sys

NAMES = ("server", "connect")


def readme_prompts(text):
    out = {}
    for name in NAMES:
        m = re.search(r"<!-- prompt:%s -->\s*```text\n(.*?)\n```" % name, text, re.S)
        if m:
            out[name] = m.group(1)
    return out


def site_prompts(text):
    out = {}
    for name in NAMES:
        m = re.search(r'<pre[^>]*\bid="prompt-%s"[^>]*><code>(.*?)</code></pre>' % name, text, re.S)
        if m:
            out[name] = html.unescape(m.group(1))
    return out


def main():
    with open("README.md", encoding="utf-8") as f:
        readme = readme_prompts(f.read())
    with open("site/index.html", encoding="utf-8") as f:
        site = site_prompts(f.read())
    ok = True
    for name in NAMES:
        if name not in readme:
            print(f"check-prompts: README.md has no <!-- prompt:{name} --> block")
            ok = False
        elif name not in site:
            print(f'check-prompts: site/index.html has no <pre id="prompt-{name}">')
            ok = False
        elif readme[name] != site[name]:
            print(f"check-prompts: the {name} prompt differs between README.md and site/index.html;"
                  " copy the README version into the site")
            ok = False
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
