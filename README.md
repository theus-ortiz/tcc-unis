# Modelo de Predição de Inadimplência

Este projeto implementa um modelo de machine learning para predição de inadimplência de alunos utilizando XGBoost com validação temporal rolling window.

## 📋 Descrição

O modelo utiliza dados históricos de inadimplência para treinar um classificador que prevê a probabilidade de inadimplência de alunos. O sistema:

- **Carrega dados** de um banco SQL Server através de stored procedure
- **Treina modelos XGBoost** de forma incremental (rolling window temporal)
- **Aplica SMOTE** para balanceamento de classes quando necessário
- **Otimiza threshold** de decisão baseado em recall mínimo requerido
- **Valida temporalmente** o modelo em diferentes períodos

## 🔧 Pré-requisitos

- Python 3.11+
- SQL Server com acesso à procedure `ZINADIMPLENCIA_PYTHON`
- Variáveis de ambiente configuradas (`.env`)

## 📦 Instalação

1. Clone o repositório:
```bash
git clone <url-do-repositorio>
cd tcc-unis
```

2. Instale as dependências:
```bash
pip install -r requirements.txt
```

3. Configure as variáveis de ambiente criando um arquivo `.env`:
```env
DB_USER=seu_usuario
DB_PASSWORD=sua_senha
DB_HOST=endereco_servidor
DB_NAME=nome_banco
```

## 🚀 Como Executar

Execute o script principal:
```bash
python modelo_inadimp.py
```

O script irá:
1. Carregar dados de 5 meses (junho a outubro de 2025)
2. Treinar modelos incrementalmente em janela rolling
3. Avaliar performance com métricas (AUC, Precision, Recall, F1)
4. Exibir as top-10 features mais importantes em cada iteração
5. Apresentar resumo final com médias das métricas

## 📊 Estrutura do Projeto

```
tcc-unis/
├── modelo_inadimp.py              # Script principal
├── requirements.txt               # Dependências do projeto
├── base.sql                       # Script SQL (se aplicável)
├── dados_inadimplencia_*.bak.csv  # Backups locais dos dados
└── README.md                      # Este arquivo
```

## ⚙️ Configurações Principais

As seguintes constantes podem ser ajustadas no arquivo `modelo_inadimp.py`:

- `MIN_POS_TRAIN = 20`: Mínimo de casos positivos para aplicar SMOTE
- `MAX_EXPAND_MONTHS = 4`: Meses para expansão (não utilizado atualmente)
- `VALIDATION_SPLIT = 0.2`: Proporção do conjunto de validação
- `REQUIRED_RECALL = 0.6`: Recall mínimo requerido na otimização de threshold
- `RANDOM_STATE = 42`: Seed para reprodutibilidade

## 📈 Hiperparâmetros do XGBoost

```python
n_estimators=300
max_depth=4
learning_rate=0.03
subsample=0.85
colsample_bytree=0.85
reg_alpha=1
reg_lambda=2
```

## 📝 Resultados

O modelo gera:
- Tabela com métricas por período de teste
- Top-10 features mais importantes em cada iteração
- Resumo final com médias de Test AUC, Recall e F1

## 🔍 Features Utilizadas

O modelo processa automaticamente todas as colunas do dataset, exceto:
- `RA` (identificador)
- `CPF` (identificador)
- `NOME_CURSO` (removido após encoding)
- `MODALIDADE` (removido após encoding)
- `MES_REFERENCIA` (usado para ordenação temporal)
- `INADIMPLENTE` (variável target)

## 📧 Contato

Para dúvidas ou sugestões, entre em contato com o desenvolvedor.
