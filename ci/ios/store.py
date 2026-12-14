"""App Store Connect release for Marchkov Helper. No third-party dependencies."""
import base64
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

APP = "6560109356"
BUNDLE = "variantconst.marchkov-ios"
TEAM = "3B84D2645W"
ROOT = "https://api.appstoreconnect.apple.com/v1/"
ARCHIVE = Path("build/ios/archive/Runner.xcarchive")
EXPORT = Path("ci/ios/ExportOptions.plist")
NOTES = Path("ci/ios/whats-new")


def token():
    # Apple expects raw r||s, whereas OpenSSL emits a DER sequence.
    def b64(data):
        return base64.urlsafe_b64encode(data).rstrip(b"=")

    now = int(time.time())
    header = {"kid": os.environ["ASC_KEY_ID"], "alg": "ES256", "typ": "JWT"}
    claims = {"iss": os.environ["ASC_ISSUER_ID"], "iat": now - 30,
              "exp": now + 600, "aud": "appstoreconnect-v1"}
    data = b".".join(b64(json.dumps(obj).encode()) for obj in (header, claims))
    der = subprocess.check_output(
        ["openssl", "dgst", "-sha256", "-sign", os.environ["ASC_KEY_PATH"]], input=data)
    if der[:1] != b"0" or der[1] != len(der) - 2:
        raise ValueError("Expected a P-256 key")
    rest, sig = der[2:], b""
    for _ in range(2):
        if rest[0] != 2:
            raise ValueError("Invalid ECDSA signature")
        end = rest[1] + 2
        sig += int.from_bytes(rest[2:end], "big").to_bytes(32, "big")
        rest = rest[end:]
    return (data + b"." + b64(sig)).decode()


def api(path, method="GET", data=None, **query):
    url = ROOT + path + ("?" + urlencode(query) if query else "")
    payload = json.dumps({"data": data}).encode() if data else None
    req = Request(url, data=payload, method=method, headers={
        "Authorization": "Bearer " + token(), "Content-Type": "application/json"})
    try:
        with urlopen(req, timeout=60) as resp:
            return json.loads(resp.read() or b"{}").get("data")
    except HTTPError as exc:
        errors = json.loads(exc.read() or b"{}").get("errors", [])
        details = ", ".join(e["code"] + " " + e.get("title", "") for e in errors)
        raise RuntimeError(f"{method} {path} failed ({exc.code}) {details}") from None


def ref(kind, identifier):
    return {"type": kind, "id": identifier}


def write(kind, identifier=None, attrs=None, **relations):
    data = {"type": kind}
    if attrs:
        data["attributes"] = attrs
    if relations:
        data["relationships"] = {k: {"data": v} for k, v in relations.items()}
    if identifier:
        data["id"] = identifier
        return api(f"{kind}/{identifier}", "PATCH", data)
    return api(kind, "POST", data)


def app_info():
    app = api(f"apps/{APP}")
    if app["attributes"]["bundleId"] != BUNDLE:
        raise RuntimeError("Unexpected App Store application")
    return app["attributes"]["primaryLocale"]


def version_info(version):
    result = api(f"apps/{APP}/appStoreVersions", **{
        "filter[platform]": "IOS", "filter[versionString]": version})
    return result[0] if result else None


def build_info(version, number):
    result = api("builds", **{"filter[app]": APP, "filter[preReleaseVersion.platform]": "IOS",
                              "filter[preReleaseVersion.version]": version, "filter[version]": number})
    if len(result) > 1:
        raise RuntimeError("Multiple matching builds")
    return result[0] if result else None


def check_compliance():
    # Match the current RSA login implementation and the submitted 3.2.0 answers.
    availability = api(f"apps/{APP}/appAvailabilityV2")
    territories = api(f"../v2/appAvailabilities/{availability['id']}/territoryAvailabilities",
                      include="territory", limit=200)
    france = [item["attributes"]["available"] for item in territories
              if item["relationships"]["territory"]["data"]["id"] == "FRA"]
    if france != [False]:
        raise RuntimeError("Recheck French export compliance before submitting")


def wait_for_build(version, number):
    for _ in range(80):
        build = build_info(version, number)
        if build:
            attrs = build["attributes"]
            if attrs["expired"] or attrs["processingState"] in ("FAILED", "INVALID"):
                raise RuntimeError("Apple rejected or expired the build")
            if attrs["processingState"] == "VALID":
                return build
        time.sleep(30)
    raise TimeoutError("Build processing timed out. Retry the same release to resume.")


def set_version(version, build_id, current, notes):
    fields = {"releaseType": "AFTER_APPROVAL"}
    build = ref("builds", build_id)
    if current:
        item = write("appStoreVersions", current["id"], attrs=fields, build=build)
    else:
        fields.update(platform="IOS", versionString=version)
        item = write("appStoreVersions", attrs=fields, app=ref("apps", APP), build=build)
    identifier = item["id"]
    localizations = api(f"appStoreVersions/{identifier}/appStoreVersionLocalizations")
    if [loc["attributes"]["locale"] for loc in localizations] != ["zh-Hans"]:
        raise RuntimeError("Check the new version's localizations in App Store Connect")
    write("appStoreVersionLocalizations", localizations[0]["id"], attrs={"whatsNew": notes})
    return identifier


def submit(version_id, build_id):
    target = ref("appStoreVersions", version_id)
    # Only submit a draft containing this single version. Never submit unrelated items.
    drafts = api(f"apps/{APP}/reviewSubmissions", **{
        "filter[platform]": "IOS", "filter[state]": "READY_FOR_REVIEW"})
    if len(drafts) > 1:
        raise RuntimeError("Multiple pending review drafts")
    if drafts:
        draft = drafts[0]
    else:
        draft = write("reviewSubmissions", attrs={"platform": "IOS"}, app=ref("apps", APP))
    sid = draft["id"]

    def items():
        return api(f"reviewSubmissions/{sid}/items", include="appStoreVersion", limit=200)

    if not items():
        write("reviewSubmissionItems", reviewSubmission=ref("reviewSubmissions", sid),
              appStoreVersion=target)
    contents = items()
    if len(contents) != 1 or contents[0]["relationships"].get("appStoreVersion", {}).get("data") != target:
        raise RuntimeError("Draft contains a different review item")
    selected = api(f"appStoreVersions/{version_id}/relationships/build")
    fields = api(f"appStoreVersions/{version_id}")["attributes"]
    if selected["id"] != build_id or fields["releaseType"] != "AFTER_APPROVAL":
        raise RuntimeError("Build or release setting changed before submission")
    result = write("reviewSubmissions", sid, attrs={"submitted": True})
    print(f"Apple review {sid}: {result['attributes']['state']}")


def main():
    version, number, mode = (os.environ[k] for k in ("VERSION", "NUMBER", "MODE"))
    if mode not in ("check", "publish") or not re.fullmatch(r"\d+\.\d+\.\d+", version):
        raise ValueError("Invalid release inputs")
    if not re.fullmatch(r"[1-9]\d*", number) or app_info() != "zh-Hans":
        raise ValueError("Check build number and primary locale")
    check_compliance()
    current = version_info(version)
    build = build_info(version, number)
    if mode == "check":
        print("Signing and read-only App Store Connect checks passed. No upload.")
        return
    if current:
        state = current["attributes"]["appStoreState"]
        if state in ("WAITING_FOR_REVIEW", "IN_REVIEW", "PENDING_APPLE_RELEASE",
                     "PROCESSING_FOR_APP_STORE", "READY_FOR_SALE"):
            selected = api(f"appStoreVersions/{current['id']}/relationships/build")
            if build and selected and selected["id"] == build["id"]:
                print(f"Already submitted: {version} ({number}), {state}")
                return
            raise RuntimeError("A different build was already submitted")
        if state not in ("PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "DEVELOPER_REJECTED"):
            raise RuntimeError(f"Manual review needed for App Store state {state}")
    notes = (NOTES / f"{version}.txt").read_text().strip()
    if not 1 <= len(notes) <= 4000:
        raise ValueError("Provide 1 to 4000 characters of Simplified Chinese release notes")
    if not build:
        ipa, = Path(os.environ["EXPORT_DIR"]).glob("*.ipa")
        subprocess.run(["xcrun", "altool", "--upload-app", "-f", str(ipa), "-t", "ios",
                        "--api-key", os.environ["ASC_KEY_ID"], "--api-issuer", os.environ["ASC_ISSUER_ID"]],
                       check=True)
    build = wait_for_build(version, number)
    encryption = build["attributes"]["usesNonExemptEncryption"]
    if encryption is None:
        write("builds", build["id"], attrs={"usesNonExemptEncryption": False})
    elif encryption is not False:
        raise RuntimeError("Unexpected encryption declaration. Check export compliance.")
    identifier = set_version(version, build["id"], current, notes)
    submit(identifier, build["id"])


if __name__ == "__main__":
    main()
