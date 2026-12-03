"""Publish the pinned Build 117 APK from its previously built Actions artifact."""

import os
from pathlib import Path
import re
import shutil
import tempfile
import zipfile

from promote_build96 import (
    CERT, REPO, api, download_api, execute, release_revision, require, sha256,
)

COMMIT = "3e5cc7ae3ffe3fcd2e7a41ed7fe21ab2f16a7603"
RUN = 47178860859
ARTIFACT = 15760194676
ARCHIVE_SHA = "5f908b8caa6f55666192bc12eda0d81b6424c96d32f8409dea9a1857d269bce2"
APK_SHA = "57d7edec93f8b8a27b487d10038357df39e7171d7f628f73d350fcd50d02cf9a"
TAG = "v1.1.3-build117"
RELEASE = 468232085
TITLE = "Money Manager 1.1.3 (Build 117)"
APK = "Money-Manager-1.1.3-build117.apk"
FILES = {APK: 96541907, APK + ".sha256": 99}
PREVIOUS = "v1.1.2-build96"


def verify_run():
    run = api(f"actions/runs/{RUN}")
    require(all(run.get(key) == value for key, value in {
        "id": RUN, "run_number": 117, "run_attempt": 1, "workflow_id": 316934059,
        "head_branch": "main", "head_sha": COMMIT, "status": "completed",
        "conclusion": "success", "event": "workflow_dispatch",
        "path": ".github/workflows/flutter_ci.yml",
    }.items()) and run["head_repository"]["full_name"] == REPO, "Source run mismatch.")
    jobs = api(f"actions/runs/{RUN}/attempts/1/jobs")["jobs"]
    require(any(job["name"] == "Build and verify signed APK"
                and job["conclusion"] == "success"
                and any(step["name"] == "Upload internal signed candidate"
                        and step["conclusion"] == "success" for step in job["steps"])
                and any(step["name"] == "Publish verified APK"
                        and step["conclusion"] == "skipped" for step in job["steps"])
                for job in jobs), "Source signing or artifact upload was not verified.")
    artifact = api(f"actions/artifacts/{ARTIFACT}")
    require(artifact["id"] == ARTIFACT and artifact["name"] == "MoneyManager-signed-candidate-117"
            and not artifact["expired"] and artifact["digest"] == f"sha256:{ARCHIVE_SHA}"
            and artifact["workflow_run"]["id"] == RUN
            and artifact["workflow_run"]["head_sha"] == COMMIT, "Artifact provenance mismatch.")


def verify_apk(path):
    tools = Path(os.environ["ANDROID_HOME"]) / "build-tools" / "34.0.0"
    require(sha256(path) == APK_SHA, "APK does not match the owner-tested SHA-256.")
    badging = execute(str(tools / "aapt"), "dump", "badging", str(path),
                      capture_output=True, text=True).stdout
    package = "package: name='com.example.money_manager' versionCode='117' versionName='1.1.3'"
    require(any(line == package or line.startswith(package + " ")
                for line in badging.splitlines()), "APK package or version mismatch.")
    report = execute(str(tools / "apksigner"), "verify", "--verbose", "--print-certs", str(path),
                     capture_output=True, text=True).stdout
    signers = re.findall(r"^Signer #\d+ certificate SHA-256 digest: ([a-f0-9]{64})$",
                         report, re.MULTILINE)
    require(signers == [CERT] and "APK Signature Scheme v2): true" in report,
            "Production certificate or signature mismatch.")


def release(draft):
    result = api(f"releases/{RELEASE}")
    require(result["id"] == RELEASE and result["tag_name"] == TAG and result["name"] == TITLE
            and result["target_commitish"] == COMMIT and result["draft"] is draft
            and not result["prerelease"] and bool(result["body"].strip()),
            "Existing release does not match the approved draft or publication.")
    names = [asset["name"] for asset in result["assets"]]
    require(len(set(names)) == len(names) and set(names) <= FILES.keys(),
            "Unexpected or duplicate release assets.")
    return result


def verify_assets(result, original, destination, *, draft):
    assets = result["assets"]
    require({asset["name"] for asset in assets} == FILES.keys(), "Missing release asset.")
    destination.mkdir()
    for asset in assets:
        name = asset["name"]
        require(asset["state"] == "uploaded" and asset["size"] == FILES[name],
                f"Incomplete release asset: {name}")
        path = destination / name
        if draft:
            download_api(f"releases/assets/{asset['id']}", path, FILES[name], release_asset=True)
        else:
            url = f"https://github.com/{REPO}/releases/download/{TAG}/{name}"
            require(asset["browser_download_url"] == url, "Unexpected public download URL.")
            execute("curl", "-fsSL", "--proto", "=https", "--proto-redir", "=https",
                    "--retry", "5", "--retry-all-errors", "--max-time", "90",
                    "--max-filesize", str(FILES[name]), "-o", str(path), url)
        require(sha256(path) == sha256(original / name), f"Release bytes differ: {name}")


def verify_tag(*, required):
    refs = api(f"git/matching-refs/tags/{TAG}")
    matches = [ref["object"] for ref in refs if ref["ref"] == f"refs/tags/{TAG}"]
    require((not matches and not required)
            or (len(matches) == 1 and matches[0]["type"] == "commit"
                and matches[0]["sha"] == COMMIT),
            "Release tag does not resolve directly to the approved commit.")


def promote(workspace):
    env = os.environ
    require(env["GITHUB_REPOSITORY"] == REPO and env["GITHUB_REF"] == "refs/heads/main"
            and env["GITHUB_EVENT_NAME"] == "workflow_dispatch"
            and env["GITHUB_ACTOR"].lower() == env["GITHUB_TRIGGERING_ACTOR"].lower() == "saisurya-06"
            and env["PUBLICATION_ENABLED"] == "true" and env["APPROVED_APK_SHA256"] == APK_SHA
            and env["RELEASE_CERT_SHA256"].replace(":", "").lower() == CERT,
            "Protected release activation or exact owner approval is missing.")
    verify_run()
    verify_tag(required=False)
    previous = api(f"releases/tags/{PREVIOUS}")
    require(not previous["draft"] and not previous["prerelease"]
            and api("releases/latest")["id"] == previous["id"]
            and any(asset["name"] == "Money-Manager-1.1.2-build96.apk"
                    for asset in previous["assets"]), "Previous production release changed.")
    draft = release(True)
    archive = workspace / "source.zip"
    download_api(f"actions/artifacts/{ARTIFACT}/zip", archive, 44903343)
    require(sha256(archive) == ARCHIVE_SHA, "Source ZIP checksum mismatch.")
    original = workspace / "original"
    original.mkdir()
    with zipfile.ZipFile(archive) as zipped:
        entries = sorted(entry.filename for entry in zipped.infolist())
        require(entries == sorted([*FILES, APK + ".metadata.txt"]), "Unexpected ZIP contents.")
        for name, size in FILES.items():
            require(zipped.getinfo(name).file_size == size, f"ZIP size mismatch: {name}")
            with zipped.open(name) as source, (original / name).open("xb") as target:
                shutil.copyfileobj(source, target)
    verify_apk(original / APK)
    require((original / (APK + ".sha256")).read_text().split() == [APK_SHA, APK],
            "Checksum sidecar mismatch.")
    require(release_revision(release(True)) == release_revision(draft),
            "Draft changed during candidate verification.")

    present = {asset["name"] for asset in draft["assets"]}
    for name in FILES.keys() - present:
        execute("gh", "release", "upload", TAG, str(original / name), "--repo", REPO)
    staged = release(True)
    verify_assets(staged, original, workspace / "draft", draft=True)
    verify_tag(required=False)
    require(api("releases/latest")["id"] == previous["id"]
            and release_revision(release(True)) == release_revision(staged),
            "Production state changed during draft verification.")
    api(f"releases/{RELEASE}", "-X", "PATCH", "-F", "draft=false", "-f", "make_latest=true")
    verify_tag(required=True)
    published = release(False)
    verify_assets(published, original, workspace / "public", draft=False)
    verify_apk(workspace / "public" / APK)
    require(api("releases/latest")["id"] == RELEASE
            and release_revision(api(f"releases/tags/{PREVIOUS}")) == release_revision(previous),
            "Latest stable release or preserved Build 96 could not be verified.")
    print(f"Published and independently verified {published['html_url']} with APK SHA-256 {APK_SHA}.")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="build117-promotion-") as work:
        promote(Path(work))
