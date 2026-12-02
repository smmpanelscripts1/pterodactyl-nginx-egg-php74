# Nginx PHP 7.4 (legacy)

Separate egg for a few PHP 7.4 sites. Do not merge into the main 8.x nginx egg.

## Import

1. Panel → Nests → Import Egg → `egg-nginx-php74.json`
2. Docker image: `ghcr.io/smmpanelscripts1/pterodactyl-nginx-egg-php74:7.4-latest`

## Local build

```bash
docker build --build-arg PHP_VERSION=7.4 -t prm/nginx-php74:7.4 .
```

## Notes

- `PHP_VERSION` fixed to `7.4`
- Auto-update disabled
- Base: `php:7.4-fpm-bullseye` + nginx
- Composer 2.2 LTS
