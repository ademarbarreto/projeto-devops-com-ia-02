import datetime

from pydantic import BaseModel


class EventBase(BaseModel):
    title: str
    description: str | None = None
    date: datetime.datetime
    location: str
    technologies: list[str] = []

class EventCreate(EventBase):
    pass

class EventUpdate(EventBase):
    pass

class Event(EventBase):
    id: int
    edit_token: str

    class Config:
        from_attributes = True
