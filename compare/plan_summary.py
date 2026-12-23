import json
import sys

PAGE_BYTES = 8192


def scanned_rows(node):
    children = node.get("Plans", [])
    if children:
        return sum(scanned_rows(child) for child in children)
    return (node["Actual Rows"] + node.get("Rows Removed by Filter", 0)) * node["Actual Loops"]


question = sys.argv[1]
result = json.load(sys.stdin)[0]
plan = result["Plan"]
pages = plan["Shared Hit Blocks"] + plan["Shared Read Blocks"]
size = pages * PAGE_BYTES
text = f"{size / 1024 ** 2:.2f} MiB" if size > 1024 ** 2 else f"{size / 1024:.2f} KiB"
print(question, "postgres", round(result["Execution Time"], 2), round(scanned_rows(plan)), text, sep="\t")
