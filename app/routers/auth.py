"""Authentication & User Profile Endpoints (/api/auth/*)."""
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import ActivityLog, Role, User
from app.schemas import TokenResponse, UserLogin, UserOut, UserRegister
from app.security import create_access_token, get_current_user, hash_password, verify_password

router = APIRouter(prefix="/api/auth", tags=["Authentication"])


def _to_user_out(user: User) -> UserOut:
    return UserOut(
        id=user.id,
        username=user.username,
        email=user.email,
        full_name=user.full_name,
        role=user.role.name if user.role else "passenger",
        is_active=user.is_active,
        created_at=user.created_at,
    )


@router.post("/register", response_model=TokenResponse, status_code=status.HTTP_201_CREATED)
def register_passenger(payload: UserRegister, db: Session = Depends(get_db)):
    """Register a new passenger account and return a JWT token."""
    if db.query(User).filter((User.username == payload.username) | (User.email == payload.email)).first():
        raise HTTPException(status_code=400, detail="Username or email already exists")

    passenger_role = db.query(Role).filter(Role.name == "passenger").first()
    if not passenger_role:
        raise HTTPException(status_code=500, detail="Passenger role is not configured")

    user = User(
        username=payload.username,
        email=payload.email,
        full_name=payload.full_name,
        password_hash=hash_password(payload.password),
        role_id=passenger_role.id,
    )
    db.add(user)
    db.add(
        ActivityLog(
            actor_username=payload.username,
            actor_role="passenger",
            action="auth:register",
            resource="users",
            details=f"New passenger registered: {payload.email}",
        )
    )
    db.commit()
    db.refresh(user)

    token = create_access_token(user.id, user.username, "passenger")
    return TokenResponse(access_token=token, user=_to_user_out(user))


@router.post("/login", response_model=TokenResponse)
def login(payload: UserLogin, db: Session = Depends(get_db)):
    """Authenticate a passenger, operator, or administrator and issue a JWT token."""
    user = db.query(User).filter(User.username == payload.username).first()
    if not user or not verify_password(payload.password, user.password_hash):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid username or password")
    if not user.is_active:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Account is deactivated")

    role_name = user.role.name if user.role else "passenger"
    db.add(
        ActivityLog(
            actor_username=user.username,
            actor_role=role_name,
            action="auth:login",
            resource="session",
            details="JWT issued via /api/auth/login",
        )
    )
    db.commit()
    token = create_access_token(user.id, user.username, role_name)
    return TokenResponse(access_token=token, user=_to_user_out(user))


@router.get("/me", response_model=UserOut)
def get_me(current_user: User = Depends(get_current_user)):
    """Return profile of the currently authenticated user."""
    return _to_user_out(current_user)
