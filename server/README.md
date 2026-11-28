# NetCare PRO HTTPS endpoint

The Linux x64 package contains the standalone `netcare-endpoint` binary.
The server accepts measurement requests only with a configured bearer token.
Transfer size is capped at 64 MiB and at most four transfers run concurrently
per server process. The application uses TLS 1.2 or newer.

Provision a certificate chain and its private key for the server domain.
Set `NETCARE_ENDPOINT_TOKEN` to an operator-managed random token such as
the output of `openssl rand -hex 32`. Pass the token through the service's
protected environment and distribute it to authorized clients.

```sh
./netcare-endpoint -listen 0.0.0.0:8443 -cert /path/to/fullchain.pem -key /path/to/privkey.pem
```

On the client, set the same token in its environment, then run the CLI with
the HTTPS origin, such as `https://speed.example.com:8443`. A custom trust
bundle can be selected with `NETCARE_CA_FILE` for a private CA. Hostname and
certificate verification remain enabled.

Use a dedicated endpoint, restrict access at the firewall to approved
clients or networks where possible, and budget bandwidth and egress for
the measurements. The server does not issue accounts or manage per-user
tokens. For an initial local smoke test, use `netcare-endpoint -demo` and
connect to `http://127.0.0.1:8787`. The demo binds to loopback only.
