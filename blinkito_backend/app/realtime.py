"""Tiny in-memory WebSocket hub.

- Admin dashboards subscribe to /admin/ws and receive every new / updated order.
- Customers subscribe to /orders/{id}/ws and receive status changes for their order.

This works for a single server process. For multiple workers, swap it for Redis pub/sub.
"""
from collections import defaultdict
from typing import Any

from fastapi import WebSocket


class ConnectionManager:
    def __init__(self) -> None:
        self.admin_sockets: set[WebSocket] = set()
        self.order_sockets: dict[int, set[WebSocket]] = defaultdict(set)

    # -- admin channel
    def add_admin(self, ws: WebSocket) -> None:
        self.admin_sockets.add(ws)

    def remove_admin(self, ws: WebSocket) -> None:
        self.admin_sockets.discard(ws)

    # -- per-order channel
    def add_order_watcher(self, order_id: int, ws: WebSocket) -> None:
        self.order_sockets[order_id].add(ws)

    def remove_order_watcher(self, order_id: int, ws: WebSocket) -> None:
        sockets = self.order_sockets.get(order_id)
        if sockets is not None:
            sockets.discard(ws)
            if not sockets:
                self.order_sockets.pop(order_id, None)

    # -- sending
    @staticmethod
    async def _send_many(sockets: set[WebSocket], message: dict[str, Any]) -> None:
        dead = []
        for ws in list(sockets):
            try:
                await ws.send_json(message)
            except Exception:  # client went away
                dead.append(ws)
        for ws in dead:
            sockets.discard(ws)

    async def broadcast_admin(self, event: str, data: dict[str, Any]) -> None:
        await self._send_many(self.admin_sockets, {"event": event, "data": data})

    async def notify_order(self, order_id: int, event: str, data: dict[str, Any]) -> None:
        sockets = self.order_sockets.get(order_id)
        if sockets:
            await self._send_many(sockets, {"event": event, "data": data})


manager = ConnectionManager()
