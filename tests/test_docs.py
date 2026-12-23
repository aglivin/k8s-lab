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
    if link.startswith(("http://", "https://", "mailto:", "#")):
        return None
    return source.parent / re.split(r"[#?]", link)[0]


@pytest.mark.parametrize("path", MARKDOWN, ids=lambda path: str(path.relative_to(ROOT)))
def test_markdown_links_exist(path):
    text = re.sub(r"```.*?```", "", path.read_text(), flags=re.S)
    targets = [local_target(link, path) for link in re.findall(r"\]\(([^)\s]+)\)", text)]
    assert [str(target) for target in targets if target and not target.exists()] == []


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


def test_diagrams_are_built_from_the_specs():
    before = {path.stem: (ROOT / f"docs/diagrams/{path.stem}.svg").read_text() for path in SPECS}
    subprocess.run(["python3", "docs/diagrams/build.py"], cwd=ROOT, check=True, capture_output=True)
    after = {path.stem: (ROOT / f"docs/diagrams/{path.stem}.svg").read_text() for path in SPECS}
    assert before == after


@pytest.mark.parametrize("path", SPECS, ids=lambda path: path.stem)
def test_svg_is_valid_xml(path):
    ET.parse(ROOT / f"docs/diagrams/{path.stem}.svg")
