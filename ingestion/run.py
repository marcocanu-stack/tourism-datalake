"""Punto di ingresso dell'acquisizione.

Uso:
    python -m ingestion.run --source istat
    python -m ingestion.run --all
"""

from __future__ import annotations

import argparse
import json
import logging
import sys

from dotenv import load_dotenv

from .adapters.eurostat import EurostatAdapter
from .adapters.istat import IstatAdapter

ADAPTERS = {
    "istat": IstatAdapter,
    "eurostat": EurostatAdapter,
    # aggiungere qui i nuovi adapter (skill add-source)
}


def main() -> int:
    load_dotenv()
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")

    parser = argparse.ArgumentParser()
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--source", choices=sorted(ADAPTERS))
    group.add_argument("--all", action="store_true")
    args = parser.parse_args()

    names = sorted(ADAPTERS) if args.all else [args.source]
    failed = False
    for name in names:
        try:
            summary = ADAPTERS[name]().run()
            print(json.dumps(summary, default=str))
        except Exception:
            logging.exception("Adapter %s fallito", name)
            failed = True
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
