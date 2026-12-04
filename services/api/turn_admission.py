"""Bound work waiting for a tutor slot before opening its database transaction."""

import asyncio
from contextlib import asynccontextmanager
from time import perf_counter

from fastapi import Request

from services.api.requests import User
from services.api.responses import ApiError
from services.api.schemas import ErrorCode


class TurnAdmission:
    """FIFO admission (asyncio's semaphore wakes waiters in order) with a global bound and at
    most `per_learner` turns in flight per learner, so one account cannot crowd out a class."""

    def __init__(self, active=2, queued=18, wait_seconds=6.0, per_learner=1):
        self.slots = asyncio.Semaphore(active)
        self.capacity = active + queued
        self.wait_seconds = wait_seconds
        self.per_learner = per_learner
        self.pending = 0
        self.by_learner: dict[str, int] = {}

    @asynccontextmanager
    async def slot(self, learner: str | None = None):
        if learner is not None and self.by_learner.get(learner, 0) >= self.per_learner:
            raise ApiError(
                429, ErrorCode.quota_exceeded, "Your previous question is still being answered."
            )
        if self.pending >= self.capacity:
            raise ApiError(429, ErrorCode.quota_exceeded, "The tutor is busy. Try again shortly.")
        self.pending += 1
        if learner is not None:
            self.by_learner[learner] = self.by_learner.get(learner, 0) + 1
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
            if learner is not None:
                left = self.by_learner[learner] - 1
                if left:
                    self.by_learner[learner] = left
                else:
                    del self.by_learner[learner]


async def admit_turn(request: Request, user: User):
    # Authenticate before using a queue slot, and resolve before the DB dependency.
    admission = getattr(request.app.state, "turn_admission", None)
    if admission is None:
        yield
        return
    async with admission.slot(user.uid) as elapsed:
        request.state.turn_queue_ms = elapsed
        yield
