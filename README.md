# AK820 Control

Projeto pessoal: um app simples para **macOS** que controla o teclado mecânico AJAZZ AK820 Pro.

## Objetivo

O software do teclado não atende bem no Mac. A ideia aqui é reunir, em um app nativo e direto, as funções que mais uso: a telinha, a iluminação e as macros.

Não é um produto nem pretende cobrir tudo o que o teclado faz.

## Funcionalidades

- **Tela:** monta slides com várias imagens e GIFs, define a ordem e a duração, mostra a prévia animada, envia para o display 128×128 (até 140 quadros), salva como GIF e acerta o relógio.
- **Tela do menu:** com a opção marcada, a imagem vira o fundo da tela do relógio do teclado. A hora anda sozinha, sem o app aberto. A posição da data e da hora é fixa, e o fundo original não pode ser recuperado.
- **Iluminação:** efeitos, brilho, velocidade, direção e cor, com um teclado desenhado que simula cada efeito.
- **Macros:** grava o que você digita e associa a uma tecla.

## Baixar

**[Baixar o AK820 Control para Mac](https://github.com/catureba/AK820-menager/releases/latest/download/AK820-Control-mac.zip)** (Apple Silicon e Intel)

1. Abra o `.zip` e arraste **AK820 Control** para a pasta Aplicativos.
2. Abra o app. O macOS vai bloquear, porque ele não é assinado com uma conta de desenvolvedor da Apple.
3. Em **Ajustes do Sistema → Privacidade e Segurança**, clique em **Abrir Mesmo Assim**.

## Requisitos

- macOS 14 ou mais novo (feito em um Mac com Apple Silicon).
- Para compilar: ferramentas de linha de comando do Xcode (`xcode-select --install`).
- AJAZZ AK820 Pro (USB `0C45:8009`) ligado **por cabo**. Bluetooth e receptor 2,4 GHz não são suportados.

## Compilar do código

```bash
git clone https://github.com/catureba/AK820-menager.git
cd AK820-menager
sh build.sh
open "build/AK820 Control.app"
```

## Estado atual

| Função | Testada no teclado |
|---|---|
| Acerto do relógio | Sim (comando confirmado pelo teclado) |
| Cor fixa | Sim |
| Imagem na tela do menu | Sim |
| Envio de imagens e slides | Ainda não |
| Gravação de macros | Ainda não |

## Avisos

- Projeto não oficial, sem vínculo com a AJAZZ. Use por sua conta e risco.
- Enviar uma imagem substitui a que está no teclado.
- Salvar macros regrava a camada principal de teclas: remapeamentos feitos em outros programas voltam ao padrão.
- A prévia da iluminação é uma aproximação.
- O app não altera o brilho da telinha; o ajuste de brilho vale para as luzes das teclas.

## Créditos

O protocolo USB vem da engenharia reversa feita por projetos sob licença MIT:
[hcristosm/ak820-linux](https://github.com/hcristosm/ak820-linux),
[gha-projects/ak820-mac](https://github.com/gha-projects/ak820-mac) e
[Twyx22/ak820-center](https://github.com/Twyx22/ak820-center).

## Licença

Código sob [MIT](LICENSE). A logo da Umbu, usada como ícone, não está coberta por essa licença.
