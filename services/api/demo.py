"""Retired synthetic-token entrypoint. Use the actual local Firebase Auth Emulator instead."""


def create_app():
    raise RuntimeError(
        "Public synthetic bearer authentication is retired. Use services.api.app:create_app "
        "with explicit firebase_emulator settings; see README.md."
    )
