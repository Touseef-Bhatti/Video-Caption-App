from datetime import datetime, timedelta, timezone
from jose import jwt, JWTError
from passlib.context import CryptContext
from fastapi import Depends, HTTPException, Request
from fastapi.security import OAuth2PasswordBearer
from app.config import get_settings

settings = get_settings()
pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")
oauth2_scheme = OAuth2PasswordBearer(tokenUrl="/api/auth/login", auto_error=False)


def hash_password(password: str) -> str:
    return pwd_context.hash(password)


def verify_password(plain: str, hashed: str) -> bool:
    return pwd_context.verify(plain, hashed)


def create_access_token(user_id: str) -> str:
    expire = datetime.now(timezone.utc) + timedelta(minutes=settings.jwt_expire_minutes)
    payload = {"sub": user_id, "exp": expire}
    return jwt.encode(payload, settings.jwt_secret, algorithm=settings.jwt_algorithm)


def decode_access_token(token: str) -> str:
    """Returns the user_id or raises HTTPException(401). Never leaks internals to the client."""
    try:
        payload = jwt.decode(token, settings.jwt_secret, algorithms=[settings.jwt_algorithm])
        user_id = payload.get("sub")
        if user_id is None:
            raise HTTPException(status_code=401, detail="Invalid authentication credentials")
        return user_id
    except JWTError:
        raise HTTPException(status_code=401, detail="Invalid or expired session. Please log in again.")


async def get_current_user_id(
    request: Request,
    token: str | None = Depends(oauth2_scheme),
) -> str:
    """Accept legacy bearer tokens and same-origin browser session cookies.

    Cookie-authenticated write requests require an allowed Origin to reduce
    cross-site request forgery risk. Bearer clients keep their existing flow.
    """
    if token:
        return decode_access_token(token)

    cookie_token = request.cookies.get("caption_session")
    if not cookie_token:
        raise HTTPException(status_code=401, detail="Not authenticated")

    if request.method not in {"GET", "HEAD", "OPTIONS"}:
        origin = request.headers.get("origin")
        allowed_origins = set(settings.cors_allowed_origins_list)
        request_origin = f"{request.url.scheme}://{request.url.netloc}"
        if not origin or (origin.rstrip("/") not in allowed_origins and origin.rstrip("/") != request_origin):
            raise HTTPException(status_code=403, detail="Invalid request origin")

    return decode_access_token(cookie_token)
