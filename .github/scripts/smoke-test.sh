#!/usr/bin/env bash
# Smoke and checkout test against a running shop, from outside, the way a customer uses it.
#
# Usage: smoke-test.sh <https://shop address>
#
#   1. Home page              DNS, load balancer, HTTPS, frontend-proxy, frontend
#   2. Product list           frontend -> product-catalog -> database
#   3. Add to cart            frontend -> cart -> Valkey
#   4. Place an order         frontend -> checkout -> cart, product-catalog, currency, shipping,
#                             quote, payment and email
# Any failure stops the pipeline, so nothing goes further.
set -euo pipefail

url="$1"
user="pipeline-test-${GITHUB_RUN_ID:-local}"

echo "1. Home page (retrying while DNS and the load balancer come up)"
for attempt in $(seq 1 20); do
  curl -fsS -o /dev/null "$url/" && break
  [ "$attempt" = 20 ] && { echo "The home page did not load"; exit 1; }
  sleep 30
done

echo "2. Product list"
product_id=$(curl -fsS "$url/api/products" | jq -r '.[0].id // empty')
[ -n "$product_id" ] || { echo "No products returned"; exit 1; }
echo "   first product: $product_id"

echo "3. Add to cart"
curl -fsS -X POST "$url/api/cart" -H 'Content-Type: application/json' \
  -d "{\"userId\":\"$user\",\"item\":{\"productId\":\"$product_id\",\"quantity\":1}}" >/dev/null

echo "4. Place an order"
order_id=$(curl -fsS -X POST "$url/api/checkout?currencyCode=USD" -H 'Content-Type: application/json' \
  -d "{\"userId\":\"$user\",\"email\":\"pipeline-test@example.com\",\"userCurrency\":\"USD\",
       \"address\":{\"streetAddress\":\"1600 Amphitheatre Parkway\",\"zipCode\":\"94043\",\"city\":\"Mountain View\",\"state\":\"CA\",\"country\":\"United States\"},
       \"creditCard\":{\"creditCardNumber\":\"4432-8015-6152-0454\",\"creditCardExpirationMonth\":1,\"creditCardExpirationYear\":2039,\"creditCardCvv\":672}}" \
  | jq -r '.orderId // empty')
[ -n "$order_id" ] || { echo "The order was not placed"; exit 1; }
echo "   order placed: $order_id"

echo "All checks passed"
