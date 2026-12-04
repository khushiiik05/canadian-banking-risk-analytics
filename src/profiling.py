"""Reusable data-profiling functions for Phase 1 (Data Understanding).

Each function takes a DataFrame and returns a small summary DataFrame or dict,
so results can be displayed in a notebook or saved to documentation.
"""
import pandas as pd


def table_overview(df: pd.DataFrame, name: str) -> dict:
    """Headline facts about one table: size, types, missing values, duplicates."""
    n_cells = df.shape[0] * df.shape[1]
    return {
        "table": name,
        "rows": df.shape[0],
        "columns": df.shape[1],
        "memory_mb": round(df.memory_usage(deep=True).sum() / 1024**2, 1),
        "numeric_cols": df.select_dtypes("number").shape[1],
        "text_cols": df.select_dtypes(exclude="number").shape[1],
        "missing_cells_pct": round(df.isna().sum().sum() / n_cells * 100, 2),
        "cols_with_missing": int((df.isna().sum() > 0).sum()),
        "duplicate_rows": int(df.duplicated().sum()),
    }


def column_profile(df: pd.DataFrame) -> pd.DataFrame:
    """One row per column: type, missing count/percent, distinct values, an example."""
    out = pd.DataFrame({
        "dtype": df.dtypes.astype(str),
        "missing": df.isna().sum(),
        "missing_pct": (df.isna().mean() * 100).round(2),
        "n_unique": df.nunique(dropna=True),
    })
    out["example"] = [
        df[c].dropna().iloc[0] if df[c].notna().any() else None for c in df.columns
    ]
    out.index.name = "column"
    return out.reset_index()


def check_primary_key(df: pd.DataFrame, cols) -> dict:
    """Is this column (or column combination) a valid primary key?

    A primary key must be present on every row (no missing values) and unique.
    """
    cols = [cols] if isinstance(cols, str) else list(cols)
    n_missing = int(df[cols].isna().any(axis=1).sum())
    n_dupes = int(df.duplicated(subset=cols).sum())
    return {
        "key": "+".join(cols),
        "rows": len(df),
        "missing_keys": n_missing,
        "duplicate_keys": n_dupes,
        "is_primary_key": n_missing == 0 and n_dupes == 0,
    }


def check_foreign_key(child: pd.DataFrame, parent: pd.DataFrame, key: str,
                      child_name: str, parent_name: str) -> dict:
    """How well does child[key] link to parent[key]?

    - orphan rows: child rows whose key is not found in the parent table
    - parent coverage: share of parent rows that have at least one child row
    - rows per parent: average number of child rows for each linked parent
    """
    child_keys = child[key].dropna()
    parent_keys = pd.Index(parent[key].dropna().unique())
    in_parent = child_keys.isin(parent_keys)
    linked_parents = pd.Index(child_keys[in_parent].unique())
    return {
        "relationship": f"{parent_name} 1 → many {child_name}",
        "key": key,
        "child_rows": len(child),
        "child_rows_matched_pct": round(in_parent.mean() * 100, 2),
        "orphan_child_rows": int((~in_parent).sum()),
        "parents_with_children_pct": round(len(linked_parents) / len(parent_keys) * 100, 2),
        "avg_rows_per_linked_parent": round(in_parent.sum() / max(len(linked_parents), 1), 1),
    }


def target_summary(df: pd.DataFrame, target: str = "TARGET") -> pd.DataFrame:
    """Count and share of each target class."""
    counts = df[target].value_counts().sort_index()
    return pd.DataFrame({
        "count": counts,
        "pct": (counts / counts.sum() * 100).round(2),
    })
