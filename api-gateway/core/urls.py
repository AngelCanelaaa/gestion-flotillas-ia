from django.urls import path, re_path
from .views import GatewayProxyView, healthz

urlpatterns = [
    # Cloud Run reserva /healthz (lo contesta Google con 404), por eso se usa /health.
    path('health', healthz),
    path('healthz', healthz),
    re_path(r'^api/(?P<path>.*)$', GatewayProxyView.as_view()),
]
