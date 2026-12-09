"""Passenger & Operator Notifications Endpoints (/api/notifications)."""
from typing import List, Optional

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from app.database import get_db
from app.models import ActivityLog, Notification, User
from app.schemas import NotificationCreate, NotificationOut
from app.security import require_roles

router = APIRouter(prefix="/api/notifications", tags=["Notifications"])


@router.get("", response_model=List[NotificationOut])
def list_notifications(
    route_id: Optional[int] = Query(default=None),
    limit: int = Query(default=30, ge=1, le=100),
    db: Session = Depends(get_db),
):
    """Retrieve transit delay notifications and service alerts."""
    query = db.query(Notification)
    if route_id is not None:
        query = query.filter((Notification.route_id == route_id) | (Notification.route_id == None))  # noqa: E711
    rows = query.order_by(Notification.created_at.desc()).limit(limit).all()
    return [
        NotificationOut(
            id=n.id,
            route_id=n.route_id,
            bus_id=n.bus_id,
            title=n.title,
            message=n.message,
            severity=n.severity,
            is_read=n.is_read,
            created_at=n.created_at,
        )
        for n in rows
    ]


@router.post("", response_model=NotificationOut, status_code=status.HTTP_201_CREATED)
def create_notification(
    payload: NotificationCreate,
    db: Session = Depends(get_db),
    current_user: User = Depends(require_roles("operator", "admin")),
):
    """Publish a service update or delay alert."""
    notif = Notification(**payload.model_dump())
    db.add(notif)
    db.add(
        ActivityLog(
            actor_username=current_user.username,
            actor_role=current_user.role.name,
            action="notification:publish",
            resource="notifications",
            details=payload.title,
        )
    )
    db.commit()
    db.refresh(notif)
    return NotificationOut(
        id=notif.id,
        route_id=notif.route_id,
        bus_id=notif.bus_id,
        title=notif.title,
        message=notif.message,
        severity=notif.severity,
        is_read=notif.is_read,
        created_at=notif.created_at,
    )


@router.post("/{notification_id}/read")
def mark_read(notification_id: int, db: Session = Depends(get_db)):
    notif = db.query(Notification).filter(Notification.id == notification_id).first()
    if not notif:
        raise HTTPException(status_code=404, detail="Notification not found")
    notif.is_read = True
    db.commit()
    return {"id": notification_id, "is_read": True}
