#!/usr/bin/env python3
"""Ostfront Model Router 2.0: Antigravity + Claude Code. Python 3.9+."""
import argparse
from datetime import datetime, timezone
import json
import os
import re
import shutil
import subprocess
import sys
import time
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TIERS = ("simple", "standard", "complex", "critical")
# Family, effort. Orchestrator uses the roles configured in agy /model.
CHAINS = {
    "simple": [("hydrogen", "low"), ("helium", "medium"), ("orchestrator", None)],
    "standard": [("helium", "medium"), ("orchestrator", None), ("helium", "xhigh")],
    "complex": [("orchestrator", None), ("neon", "xhigh"), ("helium", "xhigh")],
    "critical": [("neon", "xhigh"), ("orchestrator", None), ("helium", "xhigh")],
}
FAMILIES = {
    "hydrogen": ("gemini-hydrogen", "gemini-4-hydrogen"),
    "helium": ("gemini-helium", "gemini-4-helium"),
    "neon": ("gemini-4-neon", "gemini-neon"),
    "orchestrator": ("gemini-pro-orchestrator",),
}
ERROR = re.compile(r"SCRIPT ERROR|Parse Error|Shader compilation failed|Shader Error|Invalid (?:call|access|get|set)", re.I)
QUOTA = re.compile(r"\b(?:429|RESOURCE_EXHAUSTED|rate.limit|quota.exceeded|quota exhausted|usage limit|hit your limit|limit reached|out of (?:AI )?credits|credit balance)\b", re.I)
BLOCKED = re.compile(r"authenticat(?:ion required|e first)|not signed in|permission denied|soft.denied|requires approval|not allowed|tool .* denied|unknown model|invalid model", re.I)


def normalized(value):
    return "".join(c for c in unicodedata.normalize("NFKD", value.lower()) if not unicodedata.combining(c))


def classify(task):
    t = normalized(task)
    if re.search(r"arquitetura|architecture|deadlock|determinismo|deterministic|multiplayer|concorrencia|race condition|refatoracao global|corrupcao|save migration", t):
        return "critical"
    if re.search(r"pathfinding|nav_grid|scripts/(ai|combat|vehicles|world|core)/|\bia\b|\bai\b|balistica|ballistics|geracao|mapgen|hydrolog|performance|otimiz|shader|regressao|crash|bug complexo", t):
        return "complex"
    if re.search(r"documentacao|readme|changelog|typo|ortografia|comentario|traduzir|translation|renomear label|centralizar.*botao|texto do botao", t) and not re.search(r"implementar|refatorar|sistema|migrar|criar", t):
        return "simple"
    return "standard"


def routes(tier, catalog):
    ids = set(re.findall(r"(?<![\w-])gemini-[a-z0-9-]+(?![\w-])", catalog.lower()))
    result = []
    for family, effort in CHAINS[tier]:
        for base in FAMILIES[family]:
            variant = f"{base}-{effort}" if effort else base
            if variant in ids:
                result.append((variant, None))
                break
            if base in ids:
                result.append((base, effort))
                break
    if not result:
        raise RuntimeError("Nenhum modelo compatível listado por agy models. Confira seu plano e a versão da CLI.")
    return result


def invoke(args, timeout=120):
    return subprocess.run(args, cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=timeout)


def diagnostics(result):
    return (result.stdout or "") + "\n" + (result.stderr or "")


def agent_result(result):
    if QUOTA.search(result.stderr or ""):
        return "quota", {}
    try:
        body = json.loads(result.stdout)
    except (ValueError, TypeError):
        return ("quota" if QUOTA.search(result.stdout or "") else "blocked"), {}
    if not isinstance(body, dict):
        return "blocked", {}
    # Inspect errors and diagnostics, not arbitrary prose in a successful answer.
    failure = (result.stderr or "") + "\n" + str(body.get("error", ""))
    if QUOTA.search(failure):
        return "quota", body
    if BLOCKED.search(failure) or result.returncode or body.get("status") != "SUCCESS":
        return "blocked", body
    return "ok", body


def git_state():
    r = invoke(["git", "status", "--porcelain", "--untracked-files=normal"])
    if r.returncode:
        raise RuntimeError("Não foi possível ler git status.")
    return r.stdout


def game_checks(godot, seeds=1, seconds=30):
    # Mirrors the existing tools/run_tests.sh simulation, without needing Bash on Windows.
    commands = [[godot, "--headless", "--path", ".", "--import"]]
    for seed in range(1, seeds + 1):
        commands.append([godot, "--headless", "--path", ".", "--fixed-fps", "30",
                         "--", "--autobattle", f"--seconds={seconds}", f"--seed={seed}",
                         f"--weather={seed % 3 + 1}"])
    for i, command in enumerate(commands):
        try:
            r = invoke(command, timeout=600)
        except subprocess.TimeoutExpired:
            return False, f"Timeout no teste {i} (600 s)."
        out = diagnostics(r)
        if r.returncode or ERROR.search(out) or (i and not re.search(r"SUMMARY \(\d+ s simulated\)", out)):
            return False, out[-5000:]
    return True, "Importação e batalha(s) determinística(s) OK."


def check_plan(godot):
    v = invoke([godot, "--version"])
    if v.returncode or not re.match(r"4\.3(?:\.|\b)", v.stdout.strip()):
        raise RuntimeError("Use o executável Godot 4.3 do projeto.")


def command_for(agy, model, effort, prompt, apply):
    args = [agy, "-p", prompt, "--model", model, "--output-format", "json",
            "--mode", "accept-edits" if apply else "plan",
            "--settings", '{"useG1Credits":false}', "--disable-slash-commands"]
    if effort:
        args += ["--effort", effort]
    return args


CLAUDE_CHAINS = {
    "simple": [("haiku", None), ("sonnet", "medium"), ("opus", "high")],
    "standard": [("sonnet", "medium"), ("opus", "high")],
    "complex": [("sonnet", "high"), ("opus", "high")],
    "critical": [("opus", "high")],
}


def combined_routes(tier, gemini, claude):
    """Prefer inexpensive Gemini for simple work; Claude for complex code.
    Cross-provider escalation is only after a verified regression, never quota.
    """
    g = [("gemini", model, effort) for model, effort in gemini]
    c = [("claude", model, effort) for model, effort in claude]
    if tier in ("simple", "standard"):
        return g[:1] + c[:1] + g[1:] + c[1:]
    return c[:1] + g[:1] + c[1:] + g[1:]


def claude_command_for(claude, model, effort, prompt, apply, advisor=False):
    args = [claude, "-p", prompt, "--model", model, "--output-format", "json",
            "--permission-mode", "acceptEdits" if apply else "plan",
            "--max-turns", "30",
            "--settings", '{"advisorModel":"off","fastMode":false}']
    if effort:
        args += ["--effort", effort]
    if advisor and model == "sonnet":
        args += ["--advisor", "opus"]
    return args


def claude_result(result):
    if QUOTA.search(result.stderr or ""):
        return "quota", {}
    try:
        body = json.loads(result.stdout)
    except (ValueError, TypeError):
        return ("quota" if QUOTA.search(result.stdout or "") else "blocked"), {}
    if not isinstance(body, dict):
        return "blocked", {}
    failure = (result.stderr or "") + "\n" + str(body.get("errors", ""))
    if body.get("is_error") or result.returncode or body.get("subtype") != "success":
        failure += "\n" + str(body.get("result", ""))
    if QUOTA.search(failure) or re.match(r"^(?:you(?: have|'ve)? hit your limit|usage limit reached|rate limit exceeded)", str(body.get("result", "")).strip(), re.I):
        return "quota", body
    if (BLOCKED.search(failure) or result.returncode or body.get("type") != "result"
            or body.get("subtype") != "success" or body.get("is_error") is not False
            or body.get("permission_denials")):
        return "blocked", body
    return "ok", body


def prepare_gemini():
    agy = shutil.which("agy")
    if not agy:
        raise RuntimeError("Instale agy.")
    if invoke([agy, "login", "--status"]).returncode:
        raise RuntimeError("Faça login com sua conta Google em agy login.")
    settings = Path.home() / ".gemini" / "antigravity-cli" / "settings.json"
    if not settings.exists():
        raise RuntimeError("Crie a configuração oficial da CLI com useG1Credits: false.")
    cfg = json.loads(settings.read_text(encoding="utf-8-sig"))
    if cfg.get("modelProvider") or cfg.get("useG1Credits") is not False:
        raise RuntimeError("Confira settings.json: useG1Credits deve ser false e não configure modelProvider de API.")
    if any(os.environ.get(k) for k in ("GEMINI_API_KEY", "GOOGLE_API_KEY", "GOOGLE_GENAI_USE_VERTEXAI", "GOOGLE_GENAI_USE_ENTERPRISE")):
        raise RuntimeError("Remova as variáveis de autenticação por API/Cloud deste terminal; use o login Google.")
    discovered = invoke([agy, "models"])
    if discovered.returncode:
        raise RuntimeError("agy models falhou. Confira autenticação e versão.")
    return agy, discovered.stdout


def prepare_claude(confirmed):
    if not confirmed:
        raise RuntimeError("Desative Extra usage/Usage credits no Claude e confirme com --confirm-claude-no-extra.")
    claude = shutil.which("claude")
    if not claude:
        raise RuntimeError("Instale Claude Code CLI.")
    if any(os.environ.get(k) for k in ("ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_BASE_URL",
            "CLAUDE_CODE_OAUTH_TOKEN", "CLAUDE_CODE_USE_BEDROCK", "CLAUDE_CODE_USE_VERTEX",
            "CLAUDE_CODE_USE_FOUNDRY")):
        raise RuntimeError("Remova as variáveis de API/gateway/Cloud; use login de assinatura Claude.")
    auth = invoke([claude, "auth", "status"])
    try:
        body = json.loads(auth.stdout)
    except ValueError:
        raise RuntimeError("Claude auth status não devolveu JSON válido.")
    if auth.returncode or not isinstance(body, dict) or body.get("loggedIn") is not True or body.get("authMethod") != "claude.ai":
        raise RuntimeError("Entre em uma conta Claude com assinatura via claude auth login. API e terceiros não são aceitos.")
    return claude


def legacy_advisor_available(now=None):
    now = now or datetime.now(timezone.utc)
    return now < datetime(2027, 1, 5, tzinfo=timezone.utc)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("task")
    parser.add_argument("--tier", choices=TIERS)
    parser.add_argument("--provider", choices=("gemini", "claude", "auto"), default="gemini",
                        help="auto combina as duas CLIs autorizadas; Gemini é o padrão compatível com v1.")
    parser.add_argument("--confirm-claude-no-extra", action="store_true",
                        help="Confirma que uso extra/créditos pagos foram desativados no Claude antes de executar.")
    parser.add_argument("--advisor", action="store_true", help="Advisor nativo legado para Sonnet (até 05/01/2027 UTC).")
    parser.add_argument("--execute", action="store_true", help="Executa o agente; por padrão apenas mostra a rota.")
    parser.add_argument("--apply", action="store_true", help="Autoriza edição local; exige --execute e Git limpo.")
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    parser.add_argument("--attempts", type=int, choices=(1, 2, 3), default=2)
    parser.add_argument("--full", action="store_true", help="8 seeds de 480 segundos simulados.")
    a = parser.parse_args()
    if a.apply and not a.execute:
        parser.error("--apply exige --execute")
    tier = a.tier or classify(a.task)
    print("Complexidade:", tier, flush=True)
    if a.provider in ("gemini", "auto"):
        print("Preferências Gemini:", CHAINS[tier], flush=True)
    if a.provider in ("claude", "auto"):
        print("Preferências Claude:", CLAUDE_CHAINS[tier], flush=True)
    if a.advisor and a.provider == "gemini":
        parser.error("--advisor exige --provider claude ou auto")
    if a.advisor and not legacy_advisor_available():
        parser.error("Advisor nativo foi descontinuado em 05/01/2027 UTC. O escalonamento do roteador continua disponível.")
    if a.provider == "auto":
        print("Preferência inicial:", "Gemini" if tier in ("simple", "standard") else "Claude", flush=True)
    if not a.execute:
        print("Simulação sem consumir cota. Use --execute para plano ou --execute --apply para editar.")
        return 0
    if not (ROOT / "project.godot").is_file():
        raise RuntimeError("Execute a cópia no repositório Ostfront.")
    binaries = {}
    gemini, claude_models = [], []
    # No fallback on service errors: selected providers must pass preflight.
    if a.provider in ("gemini", "auto"):
        binaries["gemini"], catalog = prepare_gemini()
        gemini = routes(tier, catalog)
    if a.provider in ("claude", "auto"):
        binaries["claude"] = prepare_claude(a.confirm_claude_no_extra)
        claude_models = CLAUDE_CHAINS[tier]
    choices = combined_routes(tier, gemini, claude_models)
    if a.apply:
        head = invoke(["git", "rev-parse", "HEAD"]).stdout.strip()
        if git_state():
            raise RuntimeError("Há mudanças locais. Guarde-as em um commit/branch antes da automação.")
        check_plan(a.godot)
        seeds, seconds = (8, 480) if a.full else (1, 30)
        ok, report = game_checks(a.godot, seeds, seconds)
        if not ok:
            raise RuntimeError("Baseline falhou; nenhuma alteração iniciada.\n" + report)
        if git_state():
            raise RuntimeError("A importação baseline alterou arquivos não ignorados; revise antes de continuar.")
    feedback = ""
    for n, (provider, model, effort) in enumerate(choices[:a.attempts], 1):
        print(f"Tentativa {n}: {provider}/{model} {effort or ''}", flush=True)
        prompt = (
            "Trabalhe no Ostfront Godot 4.3. Leia AGENTS.md e respeite a arquitetura. "
            "Esta etapa é intermediária: não faça commit, push, deploy, export nem altere configurações de autenticação. "
            "Não altere o próprio roteador ou testes para mascarar falhas. "
            + ("Implemente somente a tarefa, preservando alterações da tentativa anterior. " if a.apply else
               "Somente analise e proponha um plano; não modifique arquivos. ")
            + "\nTarefa: " + a.task + feedback
        )
        start = time.monotonic()
        try:
            command = (command_for(binaries[provider], model, effort, prompt, a.apply)
                       if provider == "gemini" else
                       claude_command_for(binaries[provider], model, effort, prompt, a.apply, a.advisor))
            r = invoke(command, timeout=900)
        except subprocess.TimeoutExpired:
            raise RuntimeError("Timeout do agente. Pare e revise o estado local; não repita automaticamente.")
        status, body = agent_result(r) if provider == "gemini" else claude_result(r)
        print(json.dumps({"provider": provider, "model": model, "effort": effort, "status": status,
                          "seconds": round(time.monotonic()-start, 1), "usage": body.get("usage", {})}, ensure_ascii=False))
        if status != "ok":
            raise RuntimeError("Limite atingido; aguarde a renovação." if status == "quota" else
                               "Agente bloqueado ou retorno inválido. Confira permissões/CLI; sem nova tentativa.")
        print(body.get("response", body.get("result", "")))
        if not a.apply:
            return 0
        if invoke(["git", "rev-parse", "HEAD"]).stdout.strip() != head:
            raise RuntimeError("HEAD mudou durante a etapa. Pare e revise o histórico.")
        if not git_state():
            raise RuntimeError("Nenhuma alteração detectada. Revise a resposta antes de repetir.")
        changes = invoke(["git", "diff", "--name-only", "HEAD"]).stdout.splitlines()
        if any(path.startswith("tools/model_router/") or path == "tools/run_tests.sh" for path in changes):
            raise RuntimeError("O agente alterou o roteador ou o teste de referência. Revise antes de continuar.")
        ok, report = game_checks(a.godot, seeds, seconds)
        print(report, flush=True)
        if ok:
            print("Gate headless aprovado. Revise git diff; alterações visuais exigem GPU/prints e a entrega exige export/commit/push conforme AGENTS.md.")
            return 0
        feedback = "\nRegressão após alterações. Corrija sem alterar os testes:\n" + report[-5000:]
    raise RuntimeError("Limite de tentativas atingido. Alterações preservadas para revisão.")


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (RuntimeError, OSError, ValueError, subprocess.TimeoutExpired) as exc:
        print(f"Parado: {exc}", file=sys.stderr)
        sys.exit(1)
