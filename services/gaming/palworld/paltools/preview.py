"""Offline dashboard smoke test and PNGs. Development only, Playwright 1.62.0."""
from pathlib import Path
import re
import shutil
import sys
from playwright.sync_api import sync_playwright

web = Path(__file__).resolve().parent / "web"
output = Path(sys.argv[1]).resolve()
output.mkdir(parents=True, exist_ok=True)
errors = []
with sync_playwright() as p:
    browser = p.chromium.launch(executable_path=shutil.which("chromium"))
    for width, height in [(1440, 960), (820, 1080), (390, 844)]:
        page = browser.new_page(viewport={"width": width, "height": height}, offline=True)
        page.set_default_timeout(3500)
        page.on("pageerror", lambda e: errors.append(str(e)))
        page.on("request", lambda r: errors.append(r.url) if not r.url.startswith("file:") else None)
        # Render the local bundle from memory. No server or file navigation.
        html = (web / "index.html").read_text()
        page.set_content(re.sub(r"<(?:link|script)[^>]*>(?:</script>)?", "", html))
        for css in re.findall(r'href="([a-z]+[.]css)"', html):
            page.add_style_tag(path=web / css)
        for script in re.findall(r'src="([a-z]+[.]js)"', html):
            page.add_script_tag(path=web / script)
        page.wait_for_selector(".tile-open")
        for view in ("items", "pals", "docs", "overview", "players", "base"):
            page.click("#nav-" + view)
            page.wait_for_function("(s) => location.hash === '#' + s", arg=view)
            page.wait_for_timeout(100)
            assert page.evaluate("document.body.scrollWidth") <= width, (width, view)
            assert not page.locator("[data-action]:enabled").count()
            if view == "docs":
                assert "Wood" in page.locator(".ref-output").inner_text()
            page.screenshot(path=output / f"{view}-{width}.png")
        page.click("#nav-items")
        page.fill(".search input", "wood")
        page.locator(".tile-open").first.click()
        assert "Wood" in page.locator(".snippet:visible").first.inner_text()
        page.close()
    browser.close()
assert not errors, errors
print("Desktop, tablet and phone offline previews passed")
