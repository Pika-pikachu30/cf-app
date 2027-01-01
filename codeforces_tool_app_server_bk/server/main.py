import os
import re

import cloudscraper
from bs4 import BeautifulSoup
from dotenv import load_dotenv
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from database import Base, engine
from routes import router

load_dotenv()

# Create DB tables
Base.metadata.create_all(bind=engine)

app = FastAPI(title="CP Mentor AI Backend")

# Valid CORS configuration:
# Auth uses Authorization: Bearer headers (not cookies), so allow_credentials=False
# with wildcard origins is spec-compliant for dev, or explicit ALLOWED_ORIGINS in prod.
_raw_origins = os.environ.get("ALLOWED_ORIGINS", "").strip()
if _raw_origins:
    _allowed_origins = [o.strip() for o in _raw_origins.split(",") if o.strip()]
    _allow_credentials = True
else:
    _allowed_origins = ["*"]
    _allow_credentials = False

app.add_middleware(
    CORSMiddleware,
    allow_origins=_allowed_origins,
    allow_credentials=_allow_credentials,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Routes
app.include_router(router)

scraper = cloudscraper.create_scraper(
    browser={
        "browser": "chrome",
        "platform": "windows",
        "desktop": True,
    }
)


def get_editorial_url(contest_id: int) -> str | None:
    """Finds the 'Tutorial' or 'Editorial' link on the contest page using Cloudscraper."""
    url = f"https://codeforces.com/contest/{contest_id}"

    try:
        res = scraper.get(url, timeout=15)
        if res.status_code != 200:
            print(f"Failed to load contest page: {res.status_code}")
            return None

        soup = BeautifulSoup(res.text, "html.parser")
        page_title = soup.title.string if soup.title else "No Title"
        print(f"Loaded Page: {page_title}")

        if "Just a moment" in page_title:
            print("Still blocked by Cloudflare.")
            return None

        keywords = [
            "tutorial", "editorial", "tutorials", "editorials",
            "solution", "solutions", "разбор", "обзор", "решение", "решения",
        ]
        kw_re = re.compile(r"(" + "|".join(map(re.escape, keywords)) + r")", re.IGNORECASE)

        def _abs_url(href: str) -> str:
            return href if href.startswith("http") else "https://codeforces.com" + href

        # Pass 1: Prefer sidebar links whose text explicitly matches tutorial/editorial keywords
        # (avoids accidentally grabbing the Contest Announcement blog link above it)
        sidebar = soup.find("div", {"id": "sidebar"})
        if sidebar:
            links = sidebar.find_all("a", href=True)
            for link in links:
                text = link.get_text().strip()
                href = link["href"]
                if kw_re.search(text) or kw_re.search(href.lower()):
                    return _abs_url(href)

        # Pass 2: Search whole page for explicit tutorial/editorial keyword matches
        for link in soup.find_all("a", href=True):
            text = link.get_text().strip()
            href = link["href"]
            if kw_re.search(text) or kw_re.search(href.lower()):
                return _abs_url(href)

    except Exception as e:
        print(f"Scraper Error: {e}")
        return None

    return None


@app.get("/get_tutorial")
def get_tutorial(contestId: int, index: str):
    """Sync route so blocking cloudscraper calls execute in FastAPI's threadpool."""
    print(f"Attempting to fetch tutorial for Contest: {contestId}, Problem: {index}")

    blog_url = get_editorial_url(contestId)
    if not blog_url:
        print("No editorial URL found.")
        return {"tutorial": "", "error": "Editorial link not found"}

    print(f"Found Editorial URL: {blog_url}")

    try:
        res = scraper.get(blog_url, timeout=15)
        soup = BeautifulSoup(res.text, "html.parser")

        content = soup.find("div", {"class": "ttypography"})
        if not content:
            return {"tutorial": "", "error": "Could not parse blog content"}

        escaped_idx = re.escape(index.strip())
        # Anchor problem header matching so Problem "A" doesn't match the English word "a"
        start_re = re.compile(
            rf"^(?:(?:Problem|Task)\s+)?(?:{contestId}\s*)?{escaped_idx}(?:[\.\:\s\-—]|$)",
            re.IGNORECASE,
        )
        next_problem_re = re.compile(
            rf"^(?:(?:Problem|Task)\s+)?(?:{contestId}\s*)?[A-Z]\d?(?:[\.\:\s\-—]|$)",
            re.IGNORECASE,
        )

        found_text = []
        is_recording = False

        for element in content.recursiveChildGenerator():
            if getattr(element, "name", None) in ["h1", "h2", "h3", "h4", "strong", "b"]:
                text = element.get_text().strip()
                if not is_recording and start_re.match(text):
                    is_recording = True
                    continue
                elif is_recording and next_problem_re.match(text) and not start_re.match(text):
                    break

            if is_recording:
                if isinstance(element, str):
                    found_text.append(element)
                elif getattr(element, "name", None) == "br":
                    found_text.append("\n")

        full_tutorial = "".join(found_text).strip()

        if len(full_tutorial) < 50:
            print("Header parsing failed, trying regex fallback...")
            text_dump = content.get_text(separator="\n")
            pattern = rf"(?:Problem|Task|{contestId})\s*{escaped_idx}\b"
            match = re.search(pattern, text_dump, re.IGNORECASE)
            if match:
                start = match.start()
                full_tutorial = text_dump[start : start + 2500]

        return {
            "contestId": contestId,
            "index": index,
            "url": blog_url,
            "tutorial": full_tutorial,
        }

    except Exception as e:
        print(f"Tutorial Fetch Error: {e}")
        return {"tutorial": "", "error": str(e)}
