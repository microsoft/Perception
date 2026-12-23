# Security and privacy

## Intended deployment

This sample runs on a trusted Windows workstation and listens only on
`127.0.0.1`. It is not designed as an internet-facing or multi-user service.
Do not expose it through port forwarding, a reverse proxy, or a tunnel.

The collector uses delegated Microsoft Graph read access. Sign-in requires no
client secret. Tokens are obtained through the Graph SDK/Windows authentication
cache and held in process memory; this application does not write access or
refresh tokens into its JSON store.

Live activity, identities, account/application metadata, and error details are
written locally under `data`. Treat that directory and live session exports as
sensitive. The browser's local anti-forgery token is generated for each server
process; it is not a substitute for authentication on a shared deployment.

## Report privately

Do not post sensitive details or vulnerabilities in a public GitHub issue.
Follow the repository's [private security-reporting guidance](../../SECURITY.md).
Microsoft Graph service failures should go to the appropriate Microsoft support
channel, not a public issue containing tenant data.

Remove tokens, authentication records, account/tenant identifiers, customer
content, internal paths, screenshots with identities, and opaque continuation
URLs from any shared diagnostic material. Provide service request IDs and UTC
times only to the appropriate private support channel.

No third-party security certification or ownership clearance is implied by
this source distribution.
