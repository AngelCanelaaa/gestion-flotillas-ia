from django.urls import path, re_path
from .views import GatewayProxyView, healthz

urlpatterns = [
    path('healthz', healthz),
    re_path(r'^api/(?P<path>.*)$', GatewayProxyView.as_view()),
]
