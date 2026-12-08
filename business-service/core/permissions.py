import hmac

from django.conf import settings
from rest_framework.permissions import BasePermission


class HasServiceToken(BasePermission):
    """Permite el acceso a otros microservicios (p. ej. el worker de Redis Streams).

    El servicio envía la cabecera ``X-Service-Token`` con el valor de la variable
    ``SERVICE_TOKEN``. Si la variable está vacía, este permiso nunca concede acceso.
    """

    def has_permission(self, request, view):
        esperado = getattr(settings, 'SERVICE_TOKEN', '')
        recibido = request.headers.get('X-Service-Token', '')
        return bool(esperado) and hmac.compare_digest(recibido, esperado)
