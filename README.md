# FreeCam 🦸📱 — o clone sem medo

Câmera virtual pro iPhone jailbroken (iOS 16.7), estilo LordVCAM,
**imune a proxy/interceptação** e com mais fontes:

| Fonte | O que faz | Status |
|---|---|---|
| 🟢 Ao vivo | Lente real, passe direto (modo LordVCAM clássico) | esqueleto pronto |
| 🎬 Vídeo da galeria | Loop infinito de um vídeo/self escolhido | player pronto (FCSources.m) |
| 📡 Stream do OBS | HLS/rede vindo do PC (teu rosto SEM espelho) | mesmo player, URL http(s) |
| 🪞 Espelho | Flag opcional `mirror` | TODO v2 |

## Por que o LordVCAM te dava erro?
Ele detectava "ferramenta de intercepção de rede" (a proxy do HTTP Toolkit!)
e recusava trabalhar: `0xB05-01`. O FreeCam não liga pra proxy — quem manda
no código somos nós. 😎

## Build (PC Windows → nuvem)
Sem Mac aqui? Sem problema:
1. sobe a pasta `freecam/` pro GitHub;
2. o workflow `.github/workflows/build.yml` compila com Theos num runner macOS;
3. baixa o artifact `.deb`, joga no Zebra/Sileo (Chariz) e instala.

## Arquitetura
- `Tweak.xm` — injeção via MobileSubstrate em qualquer app que use AVFoundation;
- `FCSources.[hm]` — as três fontes + preferências persistidas (`fcMode`, `fcSourceURL`, `fcMirror`);
- `control` / `Makefile` — empacotamento theos rootless (/var/jb).

## Próximos passos
- [ ] Swizzle do pump de frames definitivo (conexão concreta por output);
- [ ] UI de Settings (bundle de preference) pra escolher galeria/OBS com o dedo;
- [ ] Suporte rootfull/rootless automático;
- [ ] Gesto duplo-toque pra `cycleMode` (troca de fonte na hora, tipo mágica 🎩).