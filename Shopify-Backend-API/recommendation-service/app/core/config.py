"""Application configuration loaded from environment variables (.env supported)."""

from functools import lru_cache

from pydantic import Field, SecretStr, field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Central, typed configuration for the recommendation service.

    All values can be overridden through environment variables or a `.env`
    file located in the `recommendation-service` directory.
    """

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    # --- Application identity -------------------------------------------------
    app_name: str = Field(default="Gearix Recommendation Service")
    app_version: str = Field(default="0.1.0")
    app_env: str = Field(default="development")

    # --- HTTP server ----------------------------------------------------------
    api_host: str = Field(default="127.0.0.1")
    api_port: int = Field(default=8000, ge=1, le=65535)
    refresh_api_key: SecretStr | None = Field(default=None)

    # --- Backend (ASP.NET Core) integration -----------------------------------
    # In development the ASP.NET API may run over HTTP on port 5221 when the
    # local development HTTPS certificate is not trusted. TLS verification is
    # NEVER disabled by this service. If the dev certificate is untrusted,
    # either:
    #   (a) export it once and trust it ONLY here:
    #         dotnet dev-certs https -ep certs\aspnet-dev-cert.pem --no-password --format pem
    #         BACKEND_TLS_CA_FILE=certs/aspnet-dev-cert.pem
    #   (b) use the backend HTTP profile (note: the backend redirects HTTP to
    #       HTTPS via app.UseHttpsRedirection(), so (a) is usually required).
    backend_api_base_url: str = Field(default="https://localhost:7079")
    products_endpoint: str = Field(default="/api/Product")
    backend_api_timeout: float = Field(default=10.0, gt=0)
    catalog_sync_interval_seconds: float = Field(default=30.0, gt=0, allow_inf_nan=False)
    backend_tls_ca_file: str | None = Field(default=None)

    # --- Recommendation engine ------------------------------------------------
    recommendation_top_k: int = Field(default=5, ge=1, le=50)
    min_similarity_threshold: float = Field(default=0.0, ge=0.0, le=1.0)
    exclude_out_of_stock: bool = Field(default=False)

    # --- Logging --------------------------------------------------------------
    log_level: str = Field(default="INFO")

    @field_validator("backend_api_base_url")
    @classmethod
    def _strip_trailing_slash(cls, value: str) -> str:
        return value.rstrip("/")

    @field_validator("log_level")
    @classmethod
    def _uppercase(cls, value: str) -> str:
        return value.upper()

    @field_validator("app_env")
    @classmethod
    def _environment(cls, value: str) -> str:
        return value.strip().lower()

    @field_validator("products_endpoint")
    @classmethod
    def _leading_slash(cls, value: str) -> str:
        return value if value.startswith("/") else f"/{value}"

    @field_validator("backend_tls_ca_file", mode="after")
    @classmethod
    def _ca_file_must_exist(cls, value: str | None) -> str | None:
        """Fail fast with a clear message instead of an obscure TLS error later."""
        import os

        if value is not None and not os.path.isfile(value):
            raise ValueError(
                f"BACKEND_TLS_CA_FILE '{value}' does not exist. Export the ASP.NET "
                f"development certificate first: dotnet dev-certs https "
                f"-ep {value} --no-password --format pem"
            )
        return value

    @property
    def products_url(self) -> str:
        """Fully resolved URL of the backend products endpoint."""
        return f"{self.backend_api_base_url}{self.products_endpoint}"

    @property
    def is_production(self) -> bool:
        return self.app_env == "production"


@lru_cache
def get_settings() -> Settings:
    """Return a cached settings instance (one per process)."""
    return Settings()
