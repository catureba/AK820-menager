# AK820 Control

App simples para macOS que controla o teclado AJAZZ AK820 Pro (USB `0C45:8009`, somente com cabo).

## O que faz
- **Tela:** monta slides com várias imagens e GIFs, envia para o display 128×128 (até 140 quadros), salva como GIF e acerta o relógio.
- **Iluminação:** efeitos, brilho, velocidade, direção e cor, com uma simulação visual do teclado.
- **Macros:** grava teclas digitadas e associa a uma tecla.

## Compilar
Requer macOS 14 ou mais novo e as ferramentas de linha de comando do Xcode.

```bash
sh build.sh
open "build/AK820 Control.app"
```

## Avisos
- Projeto não oficial, sem vínculo com a AJAZZ. Use por sua conta e risco.
- Enviar uma imagem substitui a que está no teclado.
- Salvar macros regrava a camada principal: remapeamentos feitos em outros programas voltam ao padrão.
- A prévia da iluminação é uma aproximação.
- Testado no teclado: acerto do relógio e envio de iluminação. O envio de slides e de macros ainda não foi validado.

## Créditos
O protocolo vem da engenharia reversa de projetos sob licença MIT:
[hcristosm/ak820-linux](https://github.com/hcristosm/ak820-linux),
[gha-projects/ak820-mac](https://github.com/gha-projects/ak820-mac) e
[Twyx22/ak820-center](https://github.com/Twyx22/ak820-center).
