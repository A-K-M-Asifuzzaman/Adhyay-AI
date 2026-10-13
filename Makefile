.PHONY: test check contract mock

test:
	uv run pytest -q

check:
	uv run ruff check services contracts
	uv run ruff format --check services contracts

contract:
	uv run python -m contracts.build
	uv run python -m contracts.seed

mock:
	uv run uvicorn services.api.mock:create_app --factory --host 127.0.0.1 --port 8000
