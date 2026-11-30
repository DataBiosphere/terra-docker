"""Opens RStudio behind a proxy that strips Leonardo's path prefix and runs R code in its console.

Run by browser_smoke_test.sh.
"""
import sys

from playwright.sync_api import sync_playwright

URL = sys.argv[1]  # e.g. http://proxy/proxy/test-project/test-runtime/rstudio


def check(description, ok):
  print(f"{'PASS' if ok else 'FAIL'}: {description}")
  if not ok:
    sys.exit(1)


with sync_playwright() as p:
  browser = p.chromium.launch()
  page = browser.new_page(viewport={'width': 1400, 'height': 900})
  errors = []
  page.on('pageerror', lambda e: errors.append(str(e)))
  # Requests that leave the prefix would miss Leonardo's proxy.
  outside = []
  page.on('request', lambda r: outside.append(r.url) if r.url.startswith('http') and not r.url.startswith(URL) else None)

  page.goto(f'{URL}/')
  console = page.locator('#rstudio_console_input')
  console.wait_for(timeout=180000)
  check('IDE loads behind the proxy prefix', True)

  console.click()
  page.keyboard.type('cat("result", Sys.getenv("GOOGLE_PROJECT"), 6 * 7, startsWith(.libPaths()[1], "/home/rstudio/R/"), "\\n")')
  page.keyboard.press('Enter')
  output = page.locator('#rstudio_console_output')
  output.get_by_text('result test-project 42 TRUE').wait_for(timeout=120000)
  check('console runs R with the runtime variables and the user library on the disk', True)

  check(f'all requests stay under the proxy prefix ({outside[:3]})', not outside)
  check(f'no uncaught page errors ({errors[:3]})', not errors)
  browser.close()

print('All browser checks passed')
