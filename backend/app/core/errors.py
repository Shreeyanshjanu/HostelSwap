"""Consistent JSON error envelope: {"ok": false, "error": {"code", "message"}}."""
from __future__ import annotations

import logging

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException

log = logging.getLogger("hostelswap")


class AppError(Exception):
    def __init__(self, message: str, status: int = 400, code: str = "bad_request"):
        super().__init__(message)
        self.message, self.status, self.code = message, status, code


def ok(data=None, **extra):
    return {"ok": True, "data": data, **extra}


def _err(status: int, code: str, message: str):
    return JSONResponse(status_code=status, content={"ok": False, "error": {"code": code, "message": message}})


def install(app: FastAPI) -> None:
    @app.exception_handler(AppError)
    async def _app(_: Request, e: AppError):
        return _err(e.status, e.code, e.message)

    @app.exception_handler(StarletteHTTPException)
    async def _http(_: Request, e: StarletteHTTPException):
        return _err(e.status_code, "http_error", str(e.detail))

    @app.exception_handler(RequestValidationError)
    async def _val(_: Request, e: RequestValidationError):
        first = e.errors()[0] if e.errors() else {}
        loc = ".".join(str(p) for p in first.get("loc", [])[1:])
        return _err(422, "validation_error", f"{loc}: {first.get('msg', 'invalid input')}".strip(": "))

    @app.exception_handler(Exception)
    async def _any(_: Request, e: Exception):
        log.exception("Unhandled error")
        return _err(500, "server_error", "Something went wrong on our side. Please try again.")
