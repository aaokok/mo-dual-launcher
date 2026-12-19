"""Publish a verified Windows package. Never execute scripts from the build artifact."""
import hashlib
import json
import os
import re
import shutil
import subprocess
import tempfile
import time
import zipfile
from datetime import datetime, timedelta, timezone
from pathlib import Path

REPO = "aaokok/mo-dual-launcher"
EXE = "MO336-Dual-Setup.exe"
INPUTS = (EXE, "engine-source.zip", "build.json", "NOTICE.txt", "使用说明.txt")
CHECKSUMS = "SHA256SUMS.txt"


def api(path, **data):
    cmd = ["gh", "api", f"repos/{REPO}/{path}"]
    if data:
        cmd += ["--method", "POST", "--input", "-"]
    return json.loads(subprocess.check_output(cmd, input=json.dumps(data).encode() if data else None))


def sha(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def verify(folder, revisions):
    for name in INPUTS:
        path = folder / name
        if not path.is_file() or path.is_symlink() or not path.stat().st_size:
            raise ValueError(f"Missing or invalid asset: {name}")
    expected = sorted(f"{sha(folder / name)}  {name}" for name in INPUTS)
    if sorted((folder / CHECKSUMS).read_text("utf-8-sig").splitlines()) != expected:
        raise ValueError("Build checksums do not match")
    meta = json.loads((folder / "build.json").read_text("utf-8-sig"))
    if any(meta.get(k) != v for k, v in revisions.items()):
        raise ValueError("Unexpected engine, HUD or launcher commit")
    patches = {p.name: sha(p) for p in Path("patches").glob("*.patch")}
    if not patches or patches != {p["name"]: p["sha256"].lower() for p in meta["patches"]}:
        raise ValueError("Patch hashes do not match")
    with (folder / EXE).open("rb") as binary:
        if binary.read(2) != b"MZ":
            raise ValueError("Invalid installer")
    with zipfile.ZipFile(folder / "engine-source.zip") as source:
        for name in ("Cargo.toml", "LICENSE-GPL", "MO-DUAL-NOTICE.txt", "src/app/telemetry_capture.rs"):
            if not source.getinfo("mo-dual-engine/" + name).file_size:
                raise ValueError("Incomplete source archive")
    # Keep filenames stable for direct downloads, including on non-Chinese Windows.
    (folder / "使用说明.txt").rename(folder / "Install.txt")
    hashes = {p.name: sha(p) for p in sorted(folder.iterdir()) if p.name != CHECKSUMS}
    (folder / CHECKSUMS).write_text("".join(f"{v}  {k}\n" for k, v in hashes.items()), encoding="utf-8")
    hashes[CHECKSUMS] = sha(folder / CHECKSUMS)
    return hashes


def download(run, name, temp):
    matches = [a for a in api(f"actions/runs/{run}/artifacts")["artifacts"]
               if a["name"] == name and not a["expired"]]
    if len(matches) != 1:
        raise ValueError("Expected one unexpired artifact for these revisions")
    artifact = matches[0]
    archive = temp / "build.zip"
    with archive.open("wb") as out:
        subprocess.run(["gh", "api", f"repos/{REPO}/actions/artifacts/{artifact['id']}/zip"],
                       stdout=out, check=True)
    if "sha256:" + sha(archive) != artifact["digest"]:
        raise ValueError("Artifact digest mismatch")
    folder = temp / "assets"
    folder.mkdir()
    with zipfile.ZipFile(archive) as bundle:
        if sorted(bundle.namelist()) != sorted((*INPUTS, CHECKSUMS)):
            raise ValueError("Unexpected artifact contents")
        for name in (*INPUTS, CHECKSUMS):
            with bundle.open(name) as src, (folder / name).open("xb") as dst:
                shutil.copyfileobj(src, dst)
    return folder


def publish(folder, hashes, revisions, tag, marker, run):
    url = f"https://github.com/{REPO}"
    notes = f"""## [下载 Windows 64 位安装包（约 141 MB）]({url}/releases/download/{tag}/{EXE})

只需下载 **{EXE}**，无需下载源码或安装编译工具。

1. 准备已安装的心灵终结 3.3.6，预留 3 GB。退出游戏、启动器和托盘中的 HUD。
2. 双击安装包，选择游戏目录里的 `MentalOmegaClient.exe`。升级前请备份并移走旧的 `MODual` 文件夹和两个快捷方式。
3. 打开游戏目录，双击「心灵终结（原版）」或「心灵终结（Rust）」。HUD 会自动识别引擎。

Rust 入口用于本地遭遇战与观战，战役和联机请选原版。此非官方构建未签名，需要 WebView2 和 .NET Framework 4.8。没有附带原版游戏。

[安装及卸载说明]({url}/releases/download/{tag}/Install.txt) · [构建记录]({url}/actions/runs/{run}) · [对应引擎源码]({url}/releases/download/{tag}/engine-source.zip)

引擎 `{revisions['engine'][:12]}` · HUD `{revisions['hud'][:12]}` · 启动器 `{revisions['launcher'][:12]}`

安装包 SHA-256 `{hashes[EXE]}`

{marker}"""
    release = next((item for item in api("releases?per_page=100") if item["tag_name"] == tag), None)
    if not release:
        # Tag the current release workflow. build.json records the exact binary
        # sources even when promoting an earlier build with identical inputs.
        release = api("releases", tag_name=tag, target_commitish=os.environ["GITHUB_SHA"],
                      name=f"MO Dual {tag} · 心灵终结 3.3.6 双引擎安装包", body=notes, draft=True)
    if marker not in release["body"]:
        raise ValueError("Tag is already in use by another build")
    missing = set(hashes) - {a["name"] for a in release["assets"]}
    if missing and release["draft"]:
        subprocess.run(["gh", "release", "upload", tag, "-R", REPO,
                        *(str(folder / name) for name in sorted(missing))], check=True)
    for _ in range(5):
        assets = api(f"releases/{release['id']}/assets")
        remote = {a["name"]: a.get("digest") for a in assets if a["state"] == "uploaded"}
        if remote == {k: "sha256:" + v for k, v in hashes.items()}:
            break
        time.sleep(3)
    else:
        raise ValueError("Uploaded assets failed verification. The draft was not published.")
    if release["draft"]:
        subprocess.run(["gh", "release", "edit", tag, "-R", REPO, "--draft=false", "--latest"], check=True)
    print(f"{url}/releases/tag/{tag}")
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as out:
        print(f"[Release {tag}]({url}/releases/tag/{tag}) · [下载 EXE]({url}/releases/download/{tag}/{EXE})", file=out)


def main():
    env = os.environ
    run = int(env["SOURCE_RUN"])
    revisions = {k: env[k.upper() + "_SHA"] for k in ("engine", "hud", "launcher")}
    if not all(re.fullmatch("[a-f0-9]{40}", value) for value in revisions.values()):
        raise ValueError("Invalid commit")
    if not re.fullmatch("[a-f0-9]{40}/[a-f0-9]{40}/[a-f0-9]{64}", env["SOURCE_KEY"]):
        raise ValueError("Invalid package fingerprint")
    marker = f"<!-- mo-dual:{env['SOURCE_KEY']} -->"
    current = api(f"actions/runs/{int(env['GITHUB_RUN_ID'])}")
    day = datetime.fromisoformat(current["created_at"]).astimezone(timezone(timedelta(hours=8)))
    tag = f"v{day:%Y.%m.%d}.{current['run_number']}"
    with tempfile.TemporaryDirectory() as tmp:
        folder = download(run, env["ARTIFACT_NAME"], Path(tmp))
        hashes = verify(folder, revisions)
        publish(folder, hashes, revisions, tag, marker, run)


if __name__ == "__main__":
    main()
