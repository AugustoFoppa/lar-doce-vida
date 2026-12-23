# Lar Doce Vida

Um jogo de simulação de vida para Windows, feito em **Godot 4.8** com GDScript, em português do Brasil.

![A casa da família](docs/imagens/casa.png)

## Feito inteiramente com o Claude

Este projeto foi desenvolvido com o **Claude** (Claude Code, da Anthropic). A pessoa dona do repositório, que nunca tinha feito um jogo, definiu o que queria e a direção visual. O Claude planejou, escreveu o código, os testes e os scripts que geram modelos, sons e músicas, e coordenou agentes com papéis de designer, desenvolvedor e testador.

## O que tem

- Criação de família, necessidades, emoções e autonomia
- Compra e construção com dois andares, cercas, piscina e casas prontas
- Receitas, carreiras, habilidades, relacionamentos, bairro, bichos e estações
- Do zero ao topo, desafios, obras com tema, acontecimentos com diário, legado e modo foto

## Como rodar

1. Instale o [Godot 4.8](https://godotengine.org/) (versão padrão).
2. Clone o repositório, abra `project.godot` e aperte **F5**.

Testes (Git Bash, com o Godot instalado via winget ou a variável `GODOT_BIN`):

```bash
bash tools/run_tests.sh
```

## Estado

Em desenvolvimento. Os testes são automáticos; o jogo ainda não passou por uma rodada de teste humano de diversão, ritmo e balanceamento, e a revisão geral de qualidade está pendente. Rostos e cabelos ainda são simples.

## Créditos

- Sons, músicas, modelos e cenário são próprios, gerados pelo código em `tools/` e `presentation/`.
- [gdUnit4](https://github.com/godot-gdunit-labs/gdUnit4) (MIT, em `addons/gdUnit4`), para os testes.
- Detalhes em [docs/design/CREDITOS.md](docs/design/CREDITOS.md).

Projeto pessoal, sem fins comerciais e sem vínculo com outros jogos ou empresas. Nenhuma licença de uso foi definida para o código e os assets.
