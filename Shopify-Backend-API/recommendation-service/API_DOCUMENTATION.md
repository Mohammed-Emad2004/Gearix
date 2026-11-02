# Gearix Recommendation Service — API Documentation

## 1. ASP.NET Core Endpoints

Base URL: `http://localhost:5221` (HTTP) or `https://localhost:7079` (HTTPS)

### 1.1 Direct Replacement Recommendations (Track A)
- **Method:** `GET`
- **Path:** `/api/recommendations/replacements/{productId}`
- **Query Parameters:**
  - `topK` (int, default=5, min=1, max=50)
  - `excludeOutOfStock` (bool, default=false)
- **Response (200 OK):**
```json
{
  "productId": 1,
  "track": "direct_replacement",
  "recommendations": [
    {
      "productId": 2,
      "name": "AMD Ryzen 5 5600X",
      "price": 5200.0,
      "stockQuantity": 8,
      "similarityScore": 0.8542,
      "reason": "Drop-in replacement: matching socket and architecture.",
      "compatibilityStatus": "CONFIRMED_COMPATIBLE",
      "warnings": [],
      "evidenceFeatures": {
        "socket": "AM4",
        "arch": "Zen 3",
        "cores": 6
      }
    }
  ]
}
```

### 1.2 Purchase Alternative Recommendations (Track B)
- **Method:** `GET`
- **Path:** `/api/recommendations/alternatives/{productId}`
- **Query Parameters:**
  - `topK` (int, default=5, min=1, max=50)
  - `excludeOutOfStock` (bool, default=false)
- **Response (200 OK):**
```json
{
  "productId": 1,
  "track": "purchase_alternative",
  "recommendations": [
    {
      "productId": 4,
      "name": "AMD Ryzen 7 7800X3D",
      "price": 16500.0,
      "stockQuantity": 6,
      "similarityScore": 0.7412,
      "reason": "Platform alternative: AM5 build option (Zen 4) for alternative system architectures.",
      "compatibilityStatus": "ALTERNATIVE",
      "warnings": [],
      "evidenceFeatures": {
        "socket": "AM5",
        "arch": "Zen 4",
        "cores": 8
      }
    }
  ]
}
```

### 1.3 General Recommendation Endpoint
- **Method:** `POST`
- **Path:** `/api/recommendations/similar`
- **Request Body:**
```json
{
  "productId": 38,
  "track": "direct_replacement",
  "topK": 5,
  "excludeOutOfStock": false
}
```

---

## 2. Python FastAPI Microservice Endpoints

Base URL: `http://localhost:8000`

### 2.1 Health Probe
- **Method:** `GET`
- **Path:** `/health`
- **Response (200 OK):**
```json
{
  "status": "healthy",
  "service": "Gearix Recommendation Service",
  "model_loaded": true,
  "products_count": 50
}
```

### 2.2 Recommendation Serving
- **Method:** `POST`
- **Path:** `/recommendations/similar`
- **Request Body:**
```json
{
  "product_id": 1,
  "track": "direct_replacement",
  "top_k": 5,
  "exclude_out_of_stock": false
}
```

### 2.3 Catalog Refresh
- **Method:** `POST`
- **Path:** `/recommendations/refresh`
- **Response (200 OK):**
```json
{
  "status": "refreshed",
  "products_count": 50,
  "model_loaded": true,
  "message": "Model refreshed successfully with 50 products."
}
```

