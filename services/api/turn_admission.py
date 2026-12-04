"""Bound work waiting for a tutor slot before opening its database transaction."""

import asyncio
from contextlib import asynccontextmanager
from time import perf_counter

from fastapi import Request

from services.api.requests import User
from services.api.responses import ApiError
from services.api.schemas import ErrorCode


class TurnAdmission:
    def __init__(self, active=2, queued=18, wait_seconds=6.0):
        self.slots = asyncio.Semaphore(active)
        self.capacity = active + queued
        self.wait_seconds = wait_seconds
        self.pending = 0

    @asynccontextmanager
    async def slot(self):
        if self.pending >= self.capacity:
            raise ApiError(429, ErrorCode.quota_exceeded, "The tutor is busy. Try again shortly.")
        self.pending += 1
        entered = False
        start = perf_counter()
        try:
            try:
                async with asyncio.timeout(self.wait_seconds):
                    await self.slots.acquire()
                    entered = True
            except TimeoutError:
                raise ApiError(
                    429, ErrorCode.quota_exceeded, "The tutor queue timed out. Try again shortly."
                ) from None
            yield (perf_counter() - start) * 1000
        finally:
            if entered:
                self.slots.release()
            self.pending -= 1


async def admit_turn(request: Request, _: User):
    # Authenticate before using a queue slot, and resolve before the DB dependency.
    admission = getattr(request.app.state, "turn_admission", None)
    if admission is None:
        yield
        return
    async with admission.slot() as elapsed:
        request.state.turn_queue_ms = elapsed
        yield
