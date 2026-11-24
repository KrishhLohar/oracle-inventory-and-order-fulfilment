"""Prepare the initial APEX 24.2 app for native export after installation."""
from pathlib import Path

ROOT = Path(__file__).resolve().parent


def quoted(value):
    return "'" + value.replace("'", "''") + "'"


def main():
    source = (ROOT / "build_app.sql.in").read_text()
    css = " ".join((ROOT / "dashboard.css").read_text().splitlines())
    script = (ROOT / "operations.js").read_text().strip()
    print(source.replace("__DASHBOARD_CSS__", quoted(css)).replace("__WAREHOUSE_SCRIPT__", quoted(script)))


if __name__ == "__main__":
    main()
