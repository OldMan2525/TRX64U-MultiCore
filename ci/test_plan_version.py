#!/usr/bin/env python3
"""T293 S1: ci/plan.py is_version_only over a throw-away git repository: a push whose changed files are all version files (the four files, a core.toml only in
its version line, documentation beside them) is version-only; one more changed line of any other file, a changed core.toml line, a new core or no change is not.
Unit and happy path.

  python3 -I ci/test_plan_version.py
"""
import os, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
fails = []


def want(name, ok):
    print(("ok   " if ok else "FAIL ") + name)
    if not ok:
        fails.append(name)


with tempfile.TemporaryDirectory() as td:
    os.environ["CI_DATA_ROOT"] = td
    import plan as P

    def g(*a):
        return subprocess.run(["git", "-C", td, "-c", "user.name=t", "-c", "user.email=t@t", *a], capture_output=True, text=True, check=True).stdout.strip()

    def put(path, text):
        full = os.path.join(td, path)
        os.makedirs(os.path.dirname(full) or td, exist_ok=True)
        open(full, "w").write(text)

    g("init", "-q")
    put("bundle.toml", 'version = "0.3.0"\n')
    put("host-app/version.toml", 'version = "0.3.0"\n')
    put("coreapp/version.toml", 'version = "0.3.0"\nbase_api = "4.1"\n')
    put("contract/version.toml", 'version = "0.3.0"\n')
    put("cores/vc20/mono/core.toml", 'version = "0.2.0"\nid = "vc20"\n')
    put("cores/x/core.toml", 'id = "x"\nversion      = "0.1.0"   # note\n[sources]\nversion = "keep"\nfiles = ["a.v"]\n')
    put("host-app/app.cc", "int a;\n")
    put("TODO.md", "x\n")
    g("add", "."); g("commit", "-q", "-m", "base")
    base = g("rev-parse", "HEAD")

    def after(edit):
        g("reset", "-q", "--hard", base)
        edit()
        g("add", "-A"); g("commit", "-q", "--allow-empty", "-m", "c")
        head = g("rev-parse", "HEAD")
        names = set(p for p in g("diff", "--name-only", "--no-renames", "-z", base, head).split("\0") if p)
        return P.is_version_only(base, head, names)

    def bump():
        for f in ("bundle.toml", "host-app/version.toml", "contract/version.toml"):
            put(f, 'version = "0.3.1"\n')
        put("coreapp/version.toml", 'version = "0.3.1"\nbase_api = "4.1"\n')

    want("the four version files only", after(bump))
    want("the literal list is the four paths", P.VERSION_FILES == ("bundle.toml", "host-app/version.toml", "coreapp/version.toml", "contract/version.toml"))
    want("one of them", after(lambda: put("bundle.toml", 'version = "0.3.1"\n')))
    want("core.toml, version line only", after(lambda: put("cores/x/core.toml", 'id = "x"\nversion      = "0.1.1"   # new\n[sources]\nversion = "keep"\nfiles = ["a.v"]\n')))
    want("version files with documentation beside them", after(lambda: (bump(), put("TODO.md", "y\n"), put("docs/specs/a.md", "z\n"))))
    want("documentation only is not version-only", not after(lambda: put("TODO.md", "y\n")))
    want("version files plus one source line", not after(lambda: (bump(), put("host-app/app.cc", "int b;\n"))))
    want("core.toml with a changed sources line", not after(lambda: put("cores/x/core.toml", 'id = "x"\nversion      = "0.1.0"\n[sources]\nversion = "keep"\nfiles = ["b.v"]\n')))
    want("core.toml with a changed version key inside a table", not after(lambda: put("cores/x/core.toml", 'id = "x"\nversion      = "0.1.0"   # note\n[sources]\nversion = "other"\nfiles = ["a.v"]\n')))
    want("a large core's mono/core.toml, version line only", after(lambda: put("cores/vc20/mono/core.toml", 'version = "0.2.1"\nid = "vc20"\n')))
    want("a large core's mono/core.toml, another line", not after(lambda: put("cores/vc20/mono/core.toml", 'version = "0.2.0"\nid = "vc21"\n')))
    want("coreapp/version.toml with base_api changed", not after(lambda: put("coreapp/version.toml", 'version = "0.3.1"\nbase_api = "4.2"\n')))
    want("host-app/version.toml with an extra line", not after(lambda: put("host-app/version.toml", 'version = "0.3.1"\nx = 1\n')))

    def move():
        bump()
        g("mv", "host-app/app.cc", "docs/app.cc") if os.makedirs(os.path.join(td, "docs"), exist_ok=True) is None else None
    want("a move of code into docs plus a bump (seen as a deletion)", not after(move))
    want("a new core.toml", not after(lambda: put("cores/y/core.toml", 'version = "0.1.0"\n')))
    want("no change", not after(lambda: None))

# the key of plan.json from make(), over this tree: a commit that only bumps bundle.toml is version-only, one that also touches code is not
here = os.path.dirname(HERE)


def tree_git(*a, env=None):
    return subprocess.run(["git", "-C", here, *a], capture_output=True, text=True, check=True, env=env).stdout.strip()


def commit_with(changes):
    idx = os.path.join(td_idx, "index")
    env = {**os.environ, "GIT_INDEX_FILE": idx, "GIT_AUTHOR_NAME": "t", "GIT_AUTHOR_EMAIL": "t@t", "GIT_COMMITTER_NAME": "t", "GIT_COMMITTER_EMAIL": "t@t"}
    if os.path.exists(idx):
        os.remove(idx)
    tree_git("read-tree", "HEAD", env=env)
    for path, text in changes.items():
        blob = subprocess.run(["git", "-C", here, "hash-object", "-w", "--stdin"], input=text, capture_output=True, text=True, check=True).stdout.strip()
        tree_git("update-index", "--add", "--cacheinfo", "100644,%s,%s" % (blob, path), env=env)
    return tree_git("commit-tree", tree_git("write-tree", env=env), "-p", "HEAD", "-m", "t", env=env)


def made(commit):
    env = {k: v for k, v in os.environ.items() if k != "CI_DATA_ROOT"}
    r = subprocess.run([sys.executable, os.path.join(HERE, "plan.py"), "make", "--base", "HEAD", "--head", commit, "--branch", "feature", "--source", "test"],
                       capture_output=True, text=True, cwd=here, env=env)
    import json
    return json.loads(r.stdout) if r.returncode == 0 else {"error": r.stderr[-300:]}


with tempfile.TemporaryDirectory() as td_idx:
    bundle = open(os.path.join(here, "bundle.toml")).read()
    bumped = bundle.replace('version = "', 'version = "9.', 1) if 'version = "' in bundle else bundle
    c1 = commit_with({"bundle.toml": bumped})
    c2 = commit_with({"bundle.toml": bumped, "host-app/version.toml": open(os.path.join(here, "host-app/version.toml")).read(), "ci/plan_probe.py": "x = 1\n"})
    p1, p2 = made(c1), made(c2)
    want("make(): plan.json version_only true for a bundle bump", p1.get("version_only") is True and "error" not in p1)
    want("make(): plan.json version_only false with a code file beside", p2.get("version_only") is False)

print("test_plan_version: %s" % ("FAILED: " + ", ".join(fails) if fails else "ok"))
sys.exit(1 if fails else 0)
