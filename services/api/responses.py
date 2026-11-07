"""v1 response envelopes and typed API errors for the live service."""

from fastapi import Request

from contracts.build import VERSION
from services.api.schemas import ErrorCode


class ApiError(Exception):
    def __init__(self, status: int, code: ErrorCode, message: str):
        super().__init__(message)
        self.status, self.code, self.message = status, code, message


def envelope(request: Request, data) -> dict:
    return {
        "status": "mock" if request.app.state.demo_enabled else "live",
        "request_id": request.state.request_id,
        "contract_version": VERSION,
        "data": data,
    }


def error_body(request_id: str, status: int, code: ErrorCode, message: str) -> dict:
    return {
        "status": "live",
        "request_id": request_id,
        "contract_version": VERSION,
        "error": {"code": code, "message": message, "retryable": status in {429, 503, 504}},
    }
