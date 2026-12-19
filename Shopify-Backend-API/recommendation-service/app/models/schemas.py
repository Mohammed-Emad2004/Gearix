"""Pydantic schemas used for validation, serialization and API contracts."""

from typing import Any

from pydantic import BaseModel, ConfigDict, Field


class ProductRecord(BaseModel):
    """A validated product as returned by the Shopify (ASP.NET Core) API.

    This mirrors the verified GET /api/Product contract (camelCase JSON):
    id, name, price, description, stockQuantity, categoryId.
    """

    model_config = ConfigDict(frozen=True)

    id: int = Field(ge=1)
    name: str = Field(min_length=1)
    price: float = Field(ge=0)
    description: str = ""
    stock_quantity: int = Field(ge=0)
    category_id: int = Field(ge=1)


# --- Health -------------------------------------------------------------------


class HealthResponse(BaseModel):
    status: str
    service: str
    model_loaded: bool
    products_count: int


# --- Recommendations ----------------------------------------------------------


class RecommendationRequest(BaseModel):
    product_id: int = Field(ge=1, description="Id of the product to base recommendations on.")
    track: str | None = Field(
        default=None,
        description=(
            "Recommendation intent track: 'direct_replacement' (DR) for in-place component "
            "substitution with compatibility filtering, or 'purchase_alternative' (PA) for "
            "role-based alternatives. When omitted, uses legacy TF-IDF cosine ranking."
        ),
    )
    top_k: int | None = Field(
        default=None,
        ge=1,
        le=50,
        description="Number of recommendations to return. Defaults to RECOMMENDATION_TOP_K.",
    )
    exclude_out_of_stock: bool | None = Field(
        default=None,
        description=(
            "Explicit business filter: when true, products with stockQuantity == 0 are "
            "excluded from the results. Defaults to the EXCLUDE_OUT_OF_STOCK setting."
        ),
    )


class RecommendationItem(BaseModel):
    model_config = ConfigDict(extra="ignore")

    product_id: int
    name: str
    price: float
    stock_quantity: int
    similarity_score: float = Field(ge=0.0, le=1.0, description="Similarity score in [0, 1].")
    reason: str
    compatibility_status: str | None = Field(
        default=None,
        description="Compatibility status: CONFIRMED_COMPATIBLE, CONDITIONAL_COMPATIBLE, UNKNOWN_COMPATIBILITY, INCOMPATIBLE, or ALTERNATIVE.",
    )
    warnings: list[str] | None = Field(
        default=None,
        description="Hardware compatibility warnings or uncertainties (e.g. clearance, BIOS).",
    )
    evidence_features: dict[str, Any] | None = Field(
        default=None,
        description="Extracted hardware features used in the recommendation decision.",
    )


class RecommendationResponse(BaseModel):
    product_id: int
    track: str | None = None
    recommendations: list[RecommendationItem]


# --- Refresh ------------------------------------------------------------------


class RefreshResponse(BaseModel):
    status: str
    products_count: int
    model_loaded: bool
    message: str


class ErrorResponse(BaseModel):
    detail: str
