import logging

import requests
from django.conf import settings
from django.http import HttpResponse, JsonResponse
from django.utils.decorators import method_decorator
from django.views import View
from django.views.decorators.csrf import csrf_exempt

logger = logging.getLogger(__name__)

# Cabeceras que no se deben copiar de una conexión HTTP a otra.
HOP_BY_HOP_REQUEST = {'host', 'content-length', 'x-serverless-authorization'}
HOP_BY_HOP_RESPONSE = {'content-encoding', 'transfer-encoding', 'connection', 'content-length'}


def resolver_destino(path):
    """Decide a qué microservicio va la petición según el prefijo del path."""
    if path.startswith('auth/'):
        return settings.IDENTITY_SERVICE_URL
    if path.startswith('ia/'):
        # SCRUM-36: el servicio de IA se activa cuando exista AI_SERVICE_URL.
        return settings.AI_SERVICE_URL or None
    return settings.BUSINESS_SERVICE_URL


def obtener_id_token(audience):
    """ID token de Google para llamar a un servicio privado de Cloud Run.

    google-auth lo pide al metadata server de Cloud Run y lo guarda en caché
    hasta que caduca, así que es barato llamarlo en cada petición.
    """
    import google.auth.transport.requests
    import google.oauth2.id_token

    auth_request = google.auth.transport.requests.Request()
    return google.oauth2.id_token.fetch_id_token(auth_request, audience)


def healthz(request):
    return JsonResponse({'status': 'ok'})


@method_decorator(csrf_exempt, name='dispatch')
class GatewayProxyView(View):
    def dispatch(self, request, *args, **kwargs):
        path = kwargs.get('path', '')

        base_url = resolver_destino(path)
        if not base_url:
            return JsonResponse({'detail': 'Servicio no disponible todavía.'}, status=503)
        target_url = f"{base_url}/api/{path}"

        # Reenviar headers (incluyendo Authorization con el JWT del usuario)
        headers = {
            key: value
            for key, value in request.headers.items()
            if key.lower() not in HOP_BY_HOP_REQUEST
        }

        if settings.GATEWAY_USE_ID_TOKEN:
            # Authorization se queda con el JWT del usuario; Cloud Run valida
            # la identidad del gateway con esta otra cabecera.
            try:
                headers['X-Serverless-Authorization'] = f"Bearer {obtener_id_token(base_url)}"
            except Exception:
                logger.exception('No se pudo obtener el ID token para %s', base_url)
                return JsonResponse({'detail': 'Error de autenticación interna del gateway.'}, status=502)

        try:
            response = requests.request(
                method=request.method,
                url=target_url,
                headers=headers,
                data=request.body,
                params=request.GET,
                allow_redirects=False,
                timeout=settings.GATEWAY_TIMEOUT_SECONDS,
            )
        except requests.exceptions.RequestException as e:
            logger.warning('Fallo al contactar %s: %s', target_url, e)
            return HttpResponse(f"Error en el API Gateway: {str(e)}", status=503)

        django_response = HttpResponse(response.content, status=response.status_code)
        for key, value in response.headers.items():
            if key.lower() not in HOP_BY_HOP_RESPONSE:
                django_response[key] = value
        return django_response
