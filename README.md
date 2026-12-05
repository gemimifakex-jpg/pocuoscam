# Pocuoscam 🐷📱 — o clone sem medo

Câmera virtual pro iPhone jailbroken (iOS 16.7), estilo LordVCAM,
**imune a proxy/interceptação** e com mais fontes:

| Fonte | O que faz | Status |
|---|---|---|
| 🟢 Ao vivo | Lente real, passe direto (modo LordVCAM clássico) | esqueleto pronto |
| 🎬 Vídeo da galeria | Loop infinito de um vídeo/self escolhido | player pronto (PSVideoSource.m) |
| 📡 Stream do OBS | HLS/rede vindo do PC (teu rosto SEM espelho) | mesmo player, URL http(s) |
| 🪞 Espelho | Flag opcional `mirror` | TODO v2 |

## Por que o LordVCAM te dava erro?
Ele detectava "ferramenta de intercepção de rede" (a proxy do HTTP Toolkit!)
e recusava trabalhar: `0xB05-01`. O Pocuoscam não liga pra proxy — quem
manda no código somos nós. 😎

## Build (PC Windows → nuvem)
1. repo no GitHub chamado `pocuoscam`;
2. o workflow `.github/workflows/build.yml` compila com Theos num runner macOS;
3. baixa o artifact `.deb`, joga no Zebra/Sileo e instala.

## Arquitetura
- `Tweak.xm` — injeção via MobileSubstrate em qualquer app que use AVFoundation;
- `PSVideoSource.[hm]` — as três fontes + preferências persistidas (`psMode`, `psSourceURL`, `psMirror`);
- `control` / `Makefile` — empacotamento theos rootless (/var/jb).

## Próximos passos
- [ ] Swizzle do pump de frames definitivo (conexão concreta por output);
- [ ] UI de Settings (bundle de preference) pra escolher galeria/OBS com o dedo;
- [ ] Suporte rootfull/rootless automático;
- [ ] Gesto duplo-toque pra `cycleMode` (troca de fonte na hora, tipo mágica 🎩).