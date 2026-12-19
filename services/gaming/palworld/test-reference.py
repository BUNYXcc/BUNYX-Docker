"""Optional browser regression check. Run with Playwright and Chromium installed."""
import shutil
from pathlib import Path

from playwright.sync_api import sync_playwright

ROOT = Path(__file__).parent / "reference"
ORIGIN = "https://guide.example.com/"
FILES = {"index.html", "app.js", "art.js", "catalogue-v1.js", "style.css"}


def check(browser, width):
    page = browser.new_page(offline=True, viewport={"width": width, "height": 900})
    page.set_default_timeout(3000)
    errors, loaded = [], set()
    page.on("pageerror", lambda exc: errors.append(str(exc)))
    page.on("console", lambda msg: errors.append(msg.text) if msg.type == "error" else None)

    def static(route):
        file = route.request.url.removeprefix(ORIGIN)
        if file not in FILES:
            errors.append(file)
            return route.abort()
        loaded.add(file)
        route.fulfill(path=ROOT / file)

    page.route("**/*", static)
    page.add_init_script("""Object.defineProperty(navigator,'clipboard',
        {value:{writeText:async text=>window.copied=text}})""")
    page.goto(ORIGIN + "index.html")
    locate = page.locator
    mobile = width <= 880
    panel = locate("#sheet" if mobile else "#builder")
    output = panel.locator(".output code")
    search = locate('[type="search"]')

    def tab(name):
        if mobile and panel.is_visible():
            panel.locator(".close").click()
        locate(f'[data-view="{name}"]').click()

    def fits():
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
        if panel.is_visible():
            assert panel.evaluate("node=>node.scrollWidth<=node.clientWidth")

    assert locate(".entry").count() == 24
    fits()
    locate("#pages button").last.click()
    assert "Page 2 " in locate("#pages").inner_text()
    locate('[aria-label="Category"]').select_option("Pal Spheres")
    assert locate(".quick code").first.inner_text() == "PalSphere"
    tab("items")
    search.fill("pal_crystal_s")
    assert locate(".entry strong").first.inner_text() == "Paldium Fragment"
    search.fill("wood")
    locate(".star").first.click()
    locate(".entry").first.click()
    assert output.inner_text() == "!give @me Wood 1000"
    panel.locator(".id").click()
    assert page.evaluate("window.copied") == "Wood"
    panel.locator('[type="number"]').fill("0")
    assert panel.locator(".primary").is_disabled()
    panel.locator('[type="number"]').fill("1000")
    fits()
    tab("pals")
    locate('[aria-label="Work suitability"]').select_option("Farming")
    fits()
    search.fill("lamball")
    locate('[aria-label="Element"]').select_option("Fire")
    assert locate(".entry").count() == 0
    locate('[aria-label="Element"]').select_option("Neutral")
    locate(".quick").first.click()
    assert page.evaluate("window.copied") == "SheepBall"
    assert locate(".quick code").first.inner_text() == "SheepBall"
    locate(".entry").first.click()
    assert output.inner_text() == "!pal.spawn @me SheepBall 50"
    assert not panel.locator('option[value="!pal.give"]').count()
    panel.locator('[aria-label="Recipient"]').fill("@two names")
    assert panel.locator(".primary").is_disabled()
    panel.locator('[aria-label="Recipient"]').fill("@Alex")
    panel.locator(".primary").click()
    assert page.evaluate("window.copied") == "!pal.spawn @Alex SheepBall 50"
    fits()
    tab("pals")
    search.fill("BOSS_SheepBall")
    locate(".entry").first.click()
    page.reload()
    tab("favorites")
    assert locate(".quick code").all_text_contents() == ["Wood"]
    tab("recent")
    assert locate(".quick code").all_text_contents() == ["BOSS_SheepBall", "SheepBall", "Wood"]
    tab("commands")
    fits()
    assert locate(".reference .badge").all_text_contents() == ["Xbox verified"] * 2 + ["XP under review", "Xbox verified", "Unavailable"]
    assert locate(".reference").last.is_disabled()
    assert locate(".example").all_text_contents() == ["!give @me Wood 1000", "!pal.spawn @me SheepBall 50", "!xp @me 1000", "!help"]
    locate(".reference").filter(has_text="Grant XP").click()
    assert output.inner_text() == "!xp @me 1000"
    panel.locator("select").select_option("!help")
    assert output.inner_text() == "!help"
    page.evaluate("() => {navigator.clipboard.writeText=()=>Promise.reject()}")
    panel.locator(".primary").click()
    assert locate("#manual textarea").input_value() == "!help"
    assert loaded == FILES and not errors, errors
    page.close()
    print(width, "passed")


if __name__ == "__main__":
    with sync_playwright() as playwright:
        chromium = playwright.chromium.launch(executable_path=shutil.which("chromium"))
        for viewport in (1440, 900, 820, 390, 320):
            check(chromium, viewport)
        chromium.close()
