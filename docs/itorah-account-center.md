# iTorah Account center — first-party native UI
Base: restored release UI 784962fdf88eb826d854872fa72998a72f0dda66.
Native layout reuses the public CustomList, SLink, SLabel, IconView and Placard.
The duplicate legacy sidebar account card is removed. The existing provider manager is reachable as a normal key-icon row inside iTorah Account and through Settings search; its credential storage is unchanged.
The new first-party row routes to an account header, create/sign-in sheets,
personal details, security, privacy, subscriptions, filtering, AI, devices,
customer support and actual existing connected-apps view. No Apple account
password, imitation Apple identity, private framework or system asset is used.
The live account issuer is not provisioned yet: release registration is explicitly
unavailable and links only to the clearly synthetic read-only account website.
The debug fixture flag permits a temporary display-name-only local preview,
no secrets, no network provider, no persistence or actual entitlement change.
Signed-in demo content is sample-only. The existing public binary gate rejects
the debug entry flag. Future production registration must use the approved
first-party identity service, public AuthenticationServices/AppAuth flow, verified
redirects and shared SDK storage; do not invent identity or merge accounts by email.
