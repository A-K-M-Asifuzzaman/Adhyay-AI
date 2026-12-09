from logging.config import fileConfig

from alembic import context
from sqlalchemy import create_engine

# Importing the modules registers their tables on Base.metadata.
from services.api import ai_ledger, catalog, learning, openai_tutor, practice  # noqa: F401
from services.api import progress, revision, rights, sources  # noqa: F401
from services.api.applink import channel  # noqa: F401
from services.api.db import Base
from services.api.settings import Settings

config = context.config
if config.config_file_name and config.attributes.get("configure_logger", True):
    fileConfig(config.config_file_name, disable_existing_loggers=False)

# Tests pass a URL explicitly; otherwise read the same typed settings as the app.
url = config.attributes.get("url") or Settings.from_env().database_url.get_secret_value()

if context.is_offline_mode():
    context.configure(url=url, target_metadata=Base.metadata, literal_binds=True)
    with context.begin_transaction():
        context.run_migrations()
else:
    with create_engine(url).connect() as connection:
        context.configure(connection=connection, target_metadata=Base.metadata)
        with context.begin_transaction():
            context.run_migrations()
