# Application library

Each application lives in its own directory:

```text
services/
└── application/
    ├── application.yaml
    ├── .env.example
    ├── README.md
    └── overrides/          # Optional
```

Use an application-specific YAML filename, configurable environment values, and purpose-specific overrides for advanced features. Runtime environment templates may be added when needed.

## Standalone deployment

From the application directory, follow its README to prepare configuration and storage, then run:

```sh
docker compose -f application.yaml up -d
```

## Modular deployment

A host-level Compose file can include selected applications using relative paths:

```yaml
include:
  - path: ../../services/application/application.yaml
```

## Storage

Prefer bind-backed named volumes for persistent application data where supported, and direct bind mounts for shared media. Prepare backing directories before deployment. Keep runtime data, real environment files, and plaintext secrets out of Git. Document platform-specific requirements and migration steps in each application README.

Advanced features should remain optional.
