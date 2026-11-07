"""Typed runtime settings read from ADHYAY_* environment variables."""

import os
from collections.abc import Mapping
from typing import Literal

from pydantic import BaseModel, ConfigDict, SecretStr, model_validator


class Settings(BaseModel):
    model_config = ConfigDict(extra="ignore", frozen=True)

    env: Literal["development", "test", "production"] = "development"
    # Secret so that a password in the URL never appears in reprs or logs.
    database_url: SecretStr
    log_level: Literal["DEBUG", "INFO", "WARNING", "ERROR"] = "INFO"

    demo_enabled: bool = False
    auth_mode: Literal["disabled", "firebase", "firebase_emulator"] = "disabled"
    firebase_project_id: str | None = None
    auth_emulator_host: str | None = None

    @model_validator(mode="after")
    def identity_environment(self):
        import re

        if self.auth_mode != "disabled":
            if not self.firebase_project_id or not re.fullmatch(
                r"[a-z][a-z0-9-]{4,62}", self.firebase_project_id
            ):
                raise ValueError("Authentication requires an explicit Firebase project ID")
        if self.auth_mode == "firebase_emulator":
            if self.env == "production" or "env" not in self.model_fields_set:
                raise ValueError("Emulator authentication requires explicit development/test")
            if not self.firebase_project_id.startswith("demo-"):
                raise ValueError("Emulator authentication requires an isolated demo- project")
            if (
                not self.auth_emulator_host
                or not re.fullmatch(r"127\.0\.0\.1:[0-9]{1,5}", self.auth_emulator_host)
                or not 1 <= int(self.auth_emulator_host.rsplit(":", 1)[1]) <= 65535
            ):
                raise ValueError("Auth Emulator must be an explicit IPv4 loopback host:port")
        elif self.auth_emulator_host is not None:
            raise ValueError("Emulator configuration forbidden outside emulator authentication")
        return self

    @model_validator(mode="after")
    def production_has_no_demo(self):
        if self.demo_enabled and "env" not in self.model_fields_set:
            raise ValueError("Demo requires an explicitly selected development/test environment")
        if self.env == "production" and self.demo_enabled:
            raise ValueError("Demo is forbidden in production")
        return self

    @classmethod
    def from_env(cls, environ: Mapping[str, str] = os.environ) -> "Settings":
        prefix = "ADHYAY_"
        values = {
            k.removeprefix(prefix).lower(): v for k, v in environ.items() if k.startswith(prefix)
        }
        if "FIREBASE_AUTH_EMULATOR_HOST" in environ:
            values["auth_emulator_host"] = environ["FIREBASE_AUTH_EMULATOR_HOST"]
        return cls.model_validate(values)
