from django.test import TestCase, override_settings
from rest_framework import status
from rest_framework.test import APIClient

URL = '/api/incidentes/'


@override_settings(SERVICE_TOKEN='token-de-prueba')
class IncidentePermisosTest(TestCase):
    """El worker crea incidentes con X-Service-Token; nadie más sin JWT (SCRUM-36)."""

    def setUp(self):
        self.client = APIClient()

    def test_sin_credenciales_rechaza(self):
        response = self.client.post(URL, {}, format='json')
        self.assertIn(response.status_code, (status.HTTP_401_UNAUTHORIZED, status.HTTP_403_FORBIDDEN))

    def test_token_incorrecto_rechaza(self):
        response = self.client.post(URL, {}, format='json', HTTP_X_SERVICE_TOKEN='otro')
        self.assertIn(response.status_code, (status.HTTP_401_UNAUTHORIZED, status.HTTP_403_FORBIDDEN))

    def test_token_correcto_pasa_permiso(self):
        # Pasa el permiso y llega a la validación: 400 por payload vacío, no 401/403.
        response = self.client.post(URL, {}, format='json', HTTP_X_SERVICE_TOKEN='token-de-prueba')
        self.assertEqual(response.status_code, status.HTTP_400_BAD_REQUEST)

    @override_settings(SERVICE_TOKEN='')
    def test_token_vacio_en_servidor_desactiva_el_permiso(self):
        response = self.client.post(URL, {}, format='json', HTTP_X_SERVICE_TOKEN='')
        self.assertIn(response.status_code, (status.HTTP_401_UNAUTHORIZED, status.HTTP_403_FORBIDDEN))
