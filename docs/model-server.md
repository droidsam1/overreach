# Setting up a model server

Run an OpenAI-compatible text server on a computer you control. Enable its model-list and chat-completions endpoints and load the model you want to use. Put an HTTPS reverse proxy in front of it with a certificate trusted by your iPhone. Use a hostname matching the certificate and make sure the phone can reach it. A private network or VPN can keep the server off the public internet.

In Settings, open **Model server (Beta)**. Enter the HTTPS address of the proxy, optionally enter its bearer token, and check the connection. Select an available model and save. The app keeps the address, model and token in the device Keychain. Remove server settings to disconnect.

Configure the server's context window to fit the shared training context and conversation together with the generated reply. Larger windows can require substantially more memory. Consult your server's settings for context size and restart or reload the model if needed. If TLS fails, check the certificate chain and hostname. If the connection fails, check the proxy, network access and token permissions.
