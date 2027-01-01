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
# Steps 2 to 4 are tried up to 5 times, 15 seconds apart: right after a rollout, a service's first
# requests can be slow while it warms up (a real fault keeps failing). Any step that still fails
# stops the pipeline, so nothing goes further.
set -euo pipefail

# Run a command up to 5 times, 15 seconds apart
retry() {
  for attempt in 1 2 3 4 5; do
    "$@" && return 0
    echo "   attempt $attempt of 5 failed, retrying in 15 seconds"
    sleep 15
  done
  return 1
}

url="$1"
user="pipeline-test-${GITHUB_RUN_ID:-local}"

echo "1. Home page (retrying while DNS and the load balancer come up)"
for attempt in $(seq 1 20); do
  curl -fsS -o /dev/null "$url/" && break
  [ "$attempt" = 20 ] && { echo "The home page did not load"; exit 1; }
  sleep 30
done

get_product() {
  product_id=$(curl -fsS "$url/api/products" | jq -r '.[0].id // empty')
  [ -n "$product_id" ]
}

add_to_cart() {
  curl -fsS -X POST "$url/api/cart" -H 'Content-Type: application/json' \
    -d "{\"userId\":\"$user\",\"item\":{\"productId\":\"$product_id\",\"quantity\":1}}" >/dev/null
}

place_order() {
  order_id=$(curl -fsS -X POST "$url/api/checkout?currencyCode=USD" -H 'Content-Type: application/json' \
  -d "{\"userId\":\"$user\",\"email\":\"pipeline-test@example.com\",\"userCurrency\":\"USD\",
       \"address\":{\"streetAddress\":\"1600 Amphitheatre Parkway\",\"zipCode\":\"94043\",\"city\":\"Mountain View\",\"state\":\"CA\",\"country\":\"United States\"},
       \"creditCard\":{\"creditCardNumber\":\"4432-8015-6152-0454\",\"creditCardExpirationMonth\":1,\"creditCardExpirationYear\":2039,\"creditCardCvv\":672}}" \
  | jq -r '.orderId // empty')
  [ -n "$order_id" ]
}

echo "2. Product list"
retry get_product || { echo "No products returned"; exit 1; }
echo "   first product: $product_id"

echo "3. Add to cart"
retry add_to_cart || { echo "Could not add to the cart"; exit 1; }

echo "4. Place an order"
retry place_order || { echo "The order was not placed"; exit 1; }
echo "   order placed: $order_id"

echo "All checks passed"
