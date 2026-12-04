# Cloudflare edge measurement candidate

Use this Worker for a controlled NetCare PRO test when a dedicated measurement server is unavailable. It implements the current app's /probe, /download and /upload routes. The Worker requires a bearer secret and accepts up to 8 MiB per transfer.

1. Create a dedicated Worker in Cloudflare Workers & Pages.
2. Copy `worker.mjs` into the Worker editor.
3. Configure `NETCARE_ENDPOINT_TOKEN` as a Cloudflare Secret using a privately generated random value. Never commit the value.
4. Deploy the Worker. Set its HTTPS origin and the same token in NetCare PRO and select 1 MiB per direction for the first test.

The measurement path ends at the Cloudflare edge selected for the device. The Workers timer advances after I/O and the edge may buffer the body. A positive receive window confirms only the bytes the Worker observed in that interval. An unmeasurable window returns 422. Validate with both clients and compare with an authorized reference before using the Worker to diagnose link capacity or publishing it as a default measurement point.

This Worker does not accept VPN traffic. It remains separate from any VPN gateway or office connector.
