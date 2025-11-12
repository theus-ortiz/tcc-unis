# %% Carregar imports
import os
import glob
import urllib.parse
import pandas as pd
import numpy as np
from sqlalchemy import create_engine, text
from dotenv import load_dotenv
from sklearn.model_selection import train_test_split
from sklearn.metrics import roc_auc_score, precision_score, recall_score, f1_score
from xgboost import XGBClassifier
from imblearn.over_sampling import SMOTE

# %% Configurações de ambiente e constantes
load_dotenv()
DB_USER = os.getenv("DB_USER")
DB_PASSWORD = os.getenv("DB_PASSWORD")
DB_HOST = os.getenv("DB_HOST")
DB_NAME = os.getenv("DB_NAME")

connection_string = f"mssql+pymssql://{DB_USER}:{urllib.parse.quote_plus(DB_PASSWORD)}@{DB_HOST}/{DB_NAME}"
engine = create_engine(connection_string)

# Hiperparâmetros
MIN_POS_TRAIN = 20
MAX_EXPAND_MONTHS = 4
VALIDATION_SPLIT = 0.2
REQUIRED_RECALL = 0.6
THRESHOLDS = np.concatenate((np.linspace(0.01,0.09,9), np.linspace(0.1,0.9,17)))
RANDOM_STATE = 42


# %% Funções auxiliares
def carregar_dados(data_base: str, force_refresh=True):
    nome_bak = f"dados_inadimplencia_{data_base.replace('-', '')}.bak.csv"
    if os.path.exists(nome_bak) and not force_refresh:
        print(f"📂 Carregando backup local: {nome_bak}")
        return pd.read_csv(nome_bak)
    print(f"⚙️ Executando procedure ZINADIMPLENCIA_PYTHON '{data_base}' ...")
    query = text("EXEC ZINADIMPLENCIA_PYTHON @DATA_BASE = :data_base")
    with engine.connect() as conn:
        df = pd.read_sql_query(query, conn, params={"data_base": data_base})
    print(f"✅ Procedure executada! {len(df)} linhas retornadas.")
    df.to_csv(nome_bak, index=False)
    print(f"💾 Backup salvo: {nome_bak}")
    return df

def carregar_bases_temporais():
    arquivos = sorted(glob.glob("dados_inadimplencia_*.bak.csv"))
    bases = []
    for arq in arquivos:
        df = pd.read_csv(arq)
        mes = arq.split("_")[-1].replace(".bak.csv", "")
        df["MES_REFERENCIA"] = pd.to_datetime(mes[:4] + "-" + mes[4:6] + "-01")
        bases.append(df)
    return sorted(bases, key=lambda x: x["MES_REFERENCIA"].iloc[0])

def preparar_Xy(df):
    df = df.copy()
    df = df.dropna(subset=["INADIMPLENTE"])
    y = df["INADIMPLENTE"].astype(int)
    X = df.drop(columns=["RA","CPF","NOME_CURSO","MODALIDADE","MES_REFERENCIA","INADIMPLENTE"], errors="ignore")
    X = pd.get_dummies(X, drop_first=True).fillna(X.median(numeric_only=True)).fillna(0)
    return X, y

def alinhar_colunas(X_train, X_test):
    missing = set(X_train.columns) - set(X_test.columns)
    extra = set(X_test.columns) - set(X_train.columns)
    for c in missing: X_test[c] = 0
    X_test = X_test.drop(columns=list(extra), errors="ignore")
    return X_train, X_test[X_train.columns]

def tune_threshold_on_val(y_val, y_proba_val, thresholds=THRESHOLDS, required_recall=REQUIRED_RECALL):
    best_t, best_p, best_r, best_f = 0.5, 0, 0, 0
    for t in thresholds:
        y_pred = (y_proba_val >= t).astype(int)
        p = precision_score(y_val, y_pred, zero_division=0)
        r = recall_score(y_val, y_pred, zero_division=0)
        f = f1_score(y_val, y_pred, zero_division=0)
        if r >= required_recall and f > best_f:
            best_t, best_p, best_r, best_f = t, p, r, f
    if best_f == 0:
        for t in thresholds:
            y_pred = (y_proba_val >= t).astype(int)
            f = f1_score(y_val, y_pred, zero_division=0)
            if f > best_f: best_t = t
    return best_t

# %% Carregar bases de dados a partir da procedure

# 🔄 Carregamento de dados para meses específico
meses = ["2025-06-01","2025-07-01","2025-08-01","2025-09-01","2025-10-01"]
for m in meses:
    carregar_dados(m, force_refresh=True)

# %% Treinamento e avaliação com XGBoost em esquema rolling temporal
def rolling_xgb_temporal():
    bases = carregar_bases_temporais()
    print(f"📦 {len(bases)} bases encontradas.")
    resultados = []

    for i in range(len(bases)-1):
        train_df = pd.concat(bases[:i+1], ignore_index=True)
        test_df = bases[i+1]
        print("\n" + "="*80)
        print(f"⏳ Treinando até {train_df['MES_REFERENCIA'].max().strftime('%Y-%m')} → Testando {test_df['MES_REFERENCIA'].iloc[0].strftime('%Y-%m')}")

        X_train, y_train = preparar_Xy(train_df)
        X_test, y_test = preparar_Xy(test_df)
        X_train, X_test = alinhar_colunas(X_train, X_test)

        if y_train.sum() < MIN_POS_TRAIN:
            print("⚠️ Poucos positivos — aplicando SMOTE.")
            sm = SMOTE(random_state=RANDOM_STATE)
            X_train, y_train = sm.fit_resample(X_train, y_train)

        X_tr, X_val, y_tr, y_val = train_test_split(X_train, y_train, test_size=VALIDATION_SPLIT,
                                                    stratify=y_train, random_state=RANDOM_STATE)

        model = XGBClassifier(
            n_estimators=300, max_depth=4, learning_rate=0.03,
            subsample=0.85, colsample_bytree=0.85, reg_alpha=1, reg_lambda=2,
            random_state=RANDOM_STATE, eval_metric='logloss'
        )
        model.fit(X_tr, y_tr)
        proba_val = model.predict_proba(X_val)[:,1]
        proba_test = model.predict_proba(X_test)[:,1]
        proba_train = model.predict_proba(X_tr)[:,1]

        thr = tune_threshold_on_val(y_val, proba_val)
        y_pred = (proba_test >= thr).astype(int)

        train_auc = roc_auc_score(y_tr, proba_train)
        test_auc = roc_auc_score(y_test, proba_test)
        diff_auc = abs(train_auc - test_auc)
        prec = precision_score(y_test, y_pred, zero_division=0)
        rec = recall_score(y_test, y_pred, zero_division=0)
        f1 = f1_score(y_test, y_pred, zero_division=0)

        print(f"📊 Train AUC: {train_auc:.3f} | Test AUC: {test_auc:.3f} | Diff: {diff_auc:.3f}")
        print(f"🎯 Precision: {prec:.3f} | Recall: {rec:.3f} | F1: {f1:.3f} | Threshold: {thr:.2f}")

        resultados.append({
            "Treino até": train_df["MES_REFERENCIA"].max().strftime("%Y-%m"),
            "Teste em": test_df["MES_REFERENCIA"].iloc[0].strftime("%Y-%m"),
            "Train AUC": train_auc, "Test AUC": test_auc,
            "Diff AUC": diff_auc, "Precision": prec,
            "Recall": rec, "F1": f1, "Threshold": thr
        })

        # Top features
        feat_imp = pd.DataFrame({
            "feature": X_train.columns,
            "importance": model.feature_importances_
        }).sort_values("importance", ascending=False).head(10)
        print("\n🏆 Top-10 variáveis mais importantes:")
        print(feat_imp.to_string(index=False))

    # Resumo final
    df = pd.DataFrame(resultados)
    print("\n" + "="*80)
    print("📈 Resumo final (média dos períodos):")
    print(df[["Test AUC","Recall","F1"]].mean().round(3))
    print("\nTabela completa:\n", df)

# %% Execução do modelo
if __name__ == "__main__":
    rolling_xgb_temporal()