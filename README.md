# Field IT

Ferramenta de diagnóstico e remediação de TI para suporte de campo, feita para rodar direto de um pendrive, sem instalar nada no computador do usuário.

## O que ela faz
- Identificação do atendimento (cliente, empresa e nº da OS) vinculada ao laudo
- Varredura de armazenamento e SSD (unidade C:) e de todas as unidades detectadas
- Medição de arquivos temporários (%TEMP% e C:\Windows\Temp)
- Status do Windows Defender e conectividade de rede/DNS na varredura
- Confiabilidade e Event Viewer (IDs 41 & 6008 — desligamentos inesperados/BSOD)
- Ficha técnica: sistema operacional, CPU, placa-mãe, GPU, RAM total e unidades detectadas
- Laudo de anomalias com relatórios inicial e final pós-correção em PDF (impressão)
- Limpeza de temporários e otimização da unidade C:
- Reset da pilha de rede e do DNS
- Varredura rápida no Windows Defender
- Reparo de arquivos do sistema (SFC)
- Restauração da imagem do Windows (DISM)
- Servidor local offline em localhost:8080, portátil via pendrive, sem instalação

## Como usar
1. Copie os arquivos para um pendrive (ou para uma pasta no computador).
2. Execute `iniciar.bat` — ele sobe o servidor local em PowerShell (`servidor.ps1`, em `localhost:8080`) e abre a interface (`index.html`) no navegador.
3. Use os diagnósticos e ações da tela conforme o problema encontrado.

> Requer Windows com PowerShell. Algumas ações podem pedir permissão de administrador.

## Tecnologias
- HTML/CSS/JavaScript (interface, Tailwind via CDN)
- PowerShell (servidor local e diagnósticos do sistema/rede)

## Sobre o projeto
Desenvolvido por Michael Henrique, profissional de suporte técnico, com apoio de inteligência artificial, a partir de problemas reais do atendimento em campo. A ideia é reunir em um só lugar as verificações e correções mais usadas no dia a dia do suporte.

## Autor
Michael Henrique — [LinkedIn](https://www.linkedin.com/in/michaelhenriquedev) · [GitHub](https://github.com/Michaelhenri)
