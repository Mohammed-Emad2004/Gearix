import pytest
from app.core.config import Settings
from pydantic import SecretStr


@pytest.mark.parametrize("environment", ["production", "staging", "PRODUCTION"])
def test_environment_normalization_and_production_detection(environment):
    settings = Settings(app_env=environment)
    assert settings.app_env == environment.lower()
    assert settings.is_production == (environment.lower() == "production")


def test_production_refresh_is_disabled_without_key(ready_app):
    ready_app.app.state.settings.app_env = "production"
    response = ready_app.post("/recommendations/refresh")
    assert response.status_code == 503


def test_refresh_requires_key_before_touching_model(ready_app, ready_manager):
    settings = ready_app.app.state.settings
    settings.app_env = "production"
    settings.refresh_api_key = SecretStr("local-test-only-admin-key")
    before = ready_manager._product_loader.call_count
    for headers in ({}, {"X-Admin-Key": "wrong-key"}):
        assert ready_app.post("/recommendations/refresh", headers=headers).status_code == 401
    assert ready_manager._product_loader.call_count == before
    response = ready_app.post(
        "/recommendations/refresh", headers={"X-Admin-Key": "local-test-only-admin-key"}
    )
    assert response.status_code == 200
