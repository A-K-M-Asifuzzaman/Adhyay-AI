"""Typed runtime settings read from ADHYAY_* environment variables."""

import os
from collections.abc import Mapping
from typing import Literal

from pydantic import BaseModel, ConfigDict, SecretStr


class Settings(BaseModel):
    model_config = ConfigDict(extra="ignore", frozen=True)

    env: Literal["development", "test", "production"] = "development"
    # Secret so that a password in the URL never appears in reprs or logs.
    database_url: SecretStr
    log_level: Literal["DEBUG", "INFO", "WARNING", "ERROR"] = "INFO"

    @classmethod
    def from_env(cls, environ: Mapping[str, str] = os.environ) -> "Settings":
        prefix = "ADHYAY_"
        return cls.model_validate(
            {k.removeprefix(prefix).lower(): v for k, v in environ.items() if k.startswith(prefix)}
        )
