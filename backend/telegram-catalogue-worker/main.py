"""Compatibility entry point for the metadata-only catalogue worker."""
import asyncio
from catalogue_sync import run

if __name__ == "__main__":
    asyncio.run(run())
