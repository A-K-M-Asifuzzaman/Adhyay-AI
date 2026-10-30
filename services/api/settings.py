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
        return cls.model_validate(
            {k.removeprefix(prefix).lower(): v for k, v in environ.items() if k.startswith(prefix)}
        )
