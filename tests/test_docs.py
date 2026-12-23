import importlib.util
import json
import re
import subprocess
import xml.etree.ElementTree as ET
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[1]
REPO_URL = "https://github.com/aglivin/k8s-lab/"
PAGES_URL = "https://aglivin.github.io/k8s-lab/"
SPECS = sorted((ROOT / "docs/diagrams/specs").glob("*.json"))
MARKDOWN = [
    ROOT / name
    for name in subprocess.run(
        ["git", "ls-files", "--cached", "--others", "--exclude-standard", "*.md"],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=True,
    ).stdout.split()
]


def local_target(link: str, source: Path) -> Path | None:
    if link.startswith(PAGES_URL):
        return ROOT / "docs" / (link.removeprefix(PAGES_URL).split("#")[0] or "index.html")
    if match := re.match(re.escape(REPO_URL) + r"(?:blob|tree)/main/([^#?]+)", link):
        return ROOT / match[1]
    if link.startswith(("http://", "https://", "mailto:", "#")):
        return None
    return source.parent / re.split(r"[#?]", link)[0]


def missing(links: list[str], source: Path) -> list[str]:
    targets = [local_target(link, source) for link in links]
    return [str(target) for target in targets if target and not target.exists()]


@pytest.mark.parametrize("path", MARKDOWN, ids=lambda path: str(path.relative_to(ROOT)))
def test_markdown_links_exist(path):
    text = re.sub(r"```.*?```", "", path.read_text(), flags=re.S)
    assert missing(re.findall(r"\]\(([^)\s]+)\)", text), path) == []


def test_runbook_page_links_exist():
    page = ROOT / "docs/index.html"
    links = re.findall(r'(?:href|src)="([^"]+)"', page.read_text())
    assert len(links) > 5
    assert missing(links, page) == []


def test_link_check_finds_a_broken_link():
    page = ROOT / "README.md"
    broken = ["nope.md", REPO_URL + "blob/main/nope.md", PAGES_URL + "nope.svg"]
    assert len(missing(broken, page)) == 3


@pytest.mark.parametrize("path", SPECS, ids=lambda path: path.stem)
def test_diagram_boxes_link_to_existing_code(path):
    hrefs = [node["href"] for node in json.loads(path.read_text())["nodes"]]
    broken = []
    for href in hrefs:
        kind, _, target = href.split("/", 2)
        file = ROOT / target
        if not (file.is_dir() if kind == "tree" else file.is_file()):
            broken.append(href)
    assert broken == []


@pytest.mark.parametrize("path", SPECS, ids=lambda path: path.stem)
def test_diagram_edges_connect_known_boxes(path):
    spec = json.loads(path.read_text())
    ids = {node["id"] for node in spec["nodes"]}
    assert len(ids) == len(spec["nodes"])
    assert {end for edge in spec["edges"] for end in (edge["from"], edge["to"])} <= ids


@pytest.mark.parametrize("path", SPECS, ids=lambda path: path.stem)
def test_svg_matches_its_spec(path):
    module_spec = importlib.util.spec_from_file_location("build", ROOT / "docs/diagrams/build.py")
    build = importlib.util.module_from_spec(module_spec)
    module_spec.loader.exec_module(build)
    style = json.loads((ROOT / "docs/diagrams/style.json").read_text())
    expected = build.build(json.loads(path.read_text()), style)
    assert (ROOT / f"docs/diagrams/{path.stem}.svg").read_text() == expected


@pytest.mark.parametrize("path", SPECS, ids=lambda path: path.stem)
def test_svg_is_valid_xml(path):
    ET.parse(ROOT / f"docs/diagrams/{path.stem}.svg")
