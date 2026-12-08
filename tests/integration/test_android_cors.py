from fastapi.testclient import TestClient

from agropolia.main import create_app


def test_android_capacitor_cors_preflight_permits_auth_headers():
    with TestClient(create_app()) as client:
        response = client.options(
            "/api/v1/auth/otp/request",
            headers={
                "Origin": "https://localhost",
                "Access-Control-Request-Method": "POST",
                "Access-Control-Request-Headers": "content-type,x-client-platform,x-client-version",
            },
        )
        assert response.status_code == 200, response.text
        assert response.headers["access-control-allow-origin"] == "https://localhost"
        assert response.headers["access-control-allow-credentials"] == "true"


def test_untrusted_android_cors_origin_is_not_accepted():
    with TestClient(create_app()) as client:
        response = client.options(
            "/api/v1/auth/otp/request",
            headers={
                "Origin": "https://untrusted.example",
                "Access-Control-Request-Method": "POST",
                "Access-Control-Request-Headers": "content-type,x-client-platform",
            },
        )
        assert response.status_code == 400
        assert response.headers.get("access-control-allow-origin") is None
