#!/usr/bin/env python3
"""Uses the two web interfaces in a real browser: upload, playback, refused deletion.

Drives a Chromium started by scripts/browser-test.sh, over the WebDriver protocol (standard
library only). Usage: browser_test.py <WebDriver URL> <application URL> <output directory> <video>...
Uploads every video through the admin page, plays the last one, and leaves three screenshots.
"""
import base64
import json
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

DROP_FILE = """
const [content, name] = arguments;
const bytes = Uint8Array.from(atob(content), c => c.charCodeAt(0));
const transfer = new DataTransfer();
transfer.items.add(new File([bytes], name, {type: 'video/mp4'}));
document.getElementById('dropZone').dispatchEvent(
  new DragEvent('drop', {dataTransfer: transfer, bubbles: true, cancelable: true}));
"""
COMPLETED = "return [...document.querySelectorAll('.status')].filter(e => e.textContent.includes('Complete')).length"
CARD = "return document.querySelector(`.video-card[data-title='${arguments[0]}']`)"
GALLERY_SHOWN = """
return getComputedStyle(document.getElementById('loading-screen')).display === 'none'
  && [...document.querySelectorAll('.video-card img')].every(image => image.complete);
"""
PLAYER = """
const video = document.getElementById('player');
return {time: video.currentTime, width: video.videoWidth, frames: video.getVideoPlaybackQuality().totalVideoFrames};
"""
DELETE_FIRST_VIDEO = """
window.confirm = () => true;
window.alert = message => { window.lastAlert = message; };
document.querySelector('.delete-btn').click();
"""


class Browser:
    """The few WebDriver commands needed here."""

    def __init__(self, server):
        self.base = f"{server}/session"
        # Chromium cannot build its own sandbox inside an unprivileged container.
        options = {"args": ["--headless=new", "--no-sandbox", "--hide-scrollbars"]}
        capabilities = {"alwaysMatch": {"browserName": "chrome", "goog:chromeOptions": options}}
        session = self._send("POST", "", {"capabilities": capabilities})
        self.base += "/" + session["sessionId"]

    def _send(self, method, path, body=None):
        data = None if body is None else json.dumps(body).encode()
        request = urllib.request.Request(self.base + path, data, {"Content-Type": "application/json"}, method=method)
        try:
            with urllib.request.urlopen(request, timeout=120) as answer:
                return json.load(answer)["value"]
        except urllib.error.HTTPError as error:
            sys.exit(f"    FAIL WebDriver {method} {path}: {json.load(error)['value']['message']}")

    def open(self, url, width, height):
        self._send("POST", "/window/rect", {"width": width, "height": height})
        self._send("POST", "/url", {"url": url})

    def run(self, script, *arguments):
        return self._send("POST", "/execute/sync", {"script": script, "args": list(arguments)})

    def click(self, element):
        (reference,) = element.values()
        self._send("POST", f"/element/{reference}/click", {})

    def screenshot(self, path):
        path.write_bytes(base64.b64decode(self._send("GET", "/screenshot")))

    def close(self):
        self._send("DELETE", "")


def wait_until(condition, description, timeout=180):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        value = condition()
        if value:
            return value
        time.sleep(0.5)
    sys.exit(f"    FAIL {description}: not after {timeout} s")


def upload(browser, url, videos, output):
    browser.open(f"{url}/admin/", 1200, 900)
    for count, video in enumerate(videos, 1):
        browser.run(DROP_FILE, base64.b64encode(video.read_bytes()).decode(), video.name)
        wait_until(lambda: browser.run(COMPLETED) == count, f"conversion of {video.name}")
        print(f"    ok   admin page: {video.name} uploaded and converted")
    browser.screenshot(output / "admin.png")


def play(browser, url, title, output):
    browser.open(f"{url}/", 1200, 900)
    wait_until(lambda: browser.run(CARD, title), f"{title} in the gallery")
    wait_until(lambda: browser.run(GALLERY_SHOWN), "end of the loading screen")
    browser.screenshot(output / "gallery.png")
    browser.click(browser.run(CARD, title))  # looked up again: the page rebuilds its cards regularly
    start = wait_until(lambda: (state := browser.run(PLAYER))["time"] > 1 and state, "start of the playback")
    time.sleep(5)
    end = browser.run(PLAYER)
    browser.screenshot(output / "player.png")
    if end["time"] - start["time"] < 3 or end["frames"] <= start["frames"] or not end["width"]:
        sys.exit(f"    FAIL playback stalled: {start} then {end}")
    print(f"    ok   client page: {title} plays, from {start['time']:.1f} s to {end['time']:.1f} s in 5 s, "
          f"{end['frames'] - start['frames']} frames")


def refuse_deletion(browser, url):
    browser.open(f"{url}/admin/", 1200, 900)
    count = "return document.querySelectorAll('.delete-btn').length"
    before = wait_until(lambda: browser.run(count), "a video on the admin page")
    browser.run(DELETE_FIRST_VIDEO)
    message = wait_until(lambda: browser.run("return window.lastAlert"), "an error message")
    if "403" not in message or browser.run(count) != before:
        sys.exit(f"    FAIL deletion: the page says '{message}'")
    print(f"    ok   admin page: deletion refused, the page says '{message}'")


def main():
    server, url, output, *videos = sys.argv[1:]
    videos, output = [Path(video) for video in videos], Path(output)
    output.mkdir(parents=True, exist_ok=True)
    browser = Browser(server)
    try:
        upload(browser, url, videos, output)
        play(browser, url, videos[-1].name, output)
        refuse_deletion(browser, url)
    finally:
        browser.close()


if __name__ == "__main__":
    main()
