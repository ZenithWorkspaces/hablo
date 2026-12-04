#!/usr/bin/env python3
"""Create the Hablo App Store record and App Store profile with the ASC API.

The distribution certificate is the one already in the shared p12. This script
does not create a certificate. It creates the bundle id, the app record, and an
iOS App Store profile, then installs that profile for xcodebuild.
"""

import base64
import json
import os
import plistlib
import stat
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

BUNDLE_ID = "com.zenithworkspaces.hablo"
PROFILE_NAME = "Hablo App Store CI"
APPLE_APP_ID = "6842952348"
APP_STORE_NAME = "Hablo de Alex"
API = "https://api.appstoreconnect.apple.com"


def fail(message: str) -> None:
    print(message, file=sys.stderr)
    raise SystemExit(1)


def b64url(data: bytes) -> bytes:
    return base64.urlsafe_b64encode(data).rstrip(b"=")


def der_ecdsa_to_raw(der: bytes) -> bytes:
    if not der or der[0] != 0x30:
        fail("ECDSA signature was not a SEQUENCE.")
    index = 2
    if der[1] & 0x80:
        index = 2 + (der[1] & 0x7F)

    def read_int(position: int) -> tuple[bytes, int]:
        if der[position] != 0x02:
            fail("ECDSA signature is missing an integer.")
        length = der[position + 1]
        start = position + 2
        return der[start:start + length], start + length

    raw_r, index = read_int(index)
    raw_s, _ = read_int(index)

    def fit(component: bytes) -> bytes:
        component = component.lstrip(b"\x00") or b"\x00"
        if len(component) > 32:
            fail("ECDSA signature component is longer than 32 bytes.")
        return component.rjust(32, b"\x00")

    return fit(raw_r) + fit(raw_s)


def raw_ecdsa_to_der(raw: bytes) -> bytes:
    if len(raw) != 64:
        fail("Raw ECDSA signature must be 64 bytes.")

    def encode(component: bytes) -> bytes:
        component = component.lstrip(b"\x00") or b"\x00"
        if component[0] & 0x80:
            component = b"\x00" + component
        return b"\x02" + bytes([len(component)]) + component

    body = encode(raw[:32]) + encode(raw[32:])
    return b"\x30" + bytes([len(body)]) + body


def make_jwt(key_path: str, key_id: str, issuer_id: str) -> str:
    now = int(time.time())
    header = b64url(json.dumps({"alg": "ES256", "kid": key_id, "typ": "JWT"}, separators=(",", ":")).encode())
    payload = b64url(json.dumps({
        "iss": issuer_id,
        "iat": now,
        "exp": now + 15 * 60,
        "aud": "appstoreconnect-v1",
    }, separators=(",", ":")).encode())
    signing_input = header + b"." + payload
    der = subprocess.check_output(["openssl", "dgst", "-sha256", "-sign", key_path], input=signing_input)
    token = signing_input + b"." + b64url(der_ecdsa_to_raw(der))
    return token.decode("ascii")


def api(token: str, method: str, path: str, body: dict | None = None) -> tuple[int, dict]:
    data = None if body is None else json.dumps(body).encode()
    request = urllib.request.Request(
        API + path,
        data=data,
        method=method,
        headers={
            "Authorization": f"Bearer {token}",
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            raw = response.read()
            return response.status, json.loads(raw) if raw else {}
    except urllib.error.HTTPError as error:
        raw = error.read().decode("utf-8", errors="replace")
        print(f"ASC {method} {path} -> {error.code}", file=sys.stderr)
        print(raw, file=sys.stderr)
        try:
            parsed = json.loads(raw) if raw else {}
        except json.JSONDecodeError:
            parsed = {"raw": raw}
        return error.code, parsed


def follow(token: str, path: str) -> list[dict]:
    items: list[dict] = []
    guard = 0
    while path and guard < 8:
        status, payload = api(token, "GET", path)
        if status >= 400:
            fail(f"ASC list failed for {path}")
        items.extend(payload.get("data") or [])
        next_link = ((payload.get("links") or {}).get("next")) or ""
        if next_link.startswith(API):
            path = next_link[len(API):]
        else:
            path = ""
        guard += 1
    return items


def cert_serial_from_p12(p12_path: str, password: str) -> str:
    pem_path = p12_path + ".cert.pem"
    env = os.environ.copy()
    env["P12_PASSWORD"] = password
    commands = [
        ["openssl", "pkcs12", "-in", p12_path, "-clcerts", "-nokeys", "-passin", "env:P12_PASSWORD", "-out", pem_path],
        ["openssl", "pkcs12", "-in", p12_path, "-clcerts", "-nokeys", "-legacy", "-passin", "env:P12_PASSWORD", "-out", pem_path],
    ]
    last_error = ""
    for command in commands:
        result = subprocess.run(command, env=env, capture_output=True, text=True)
        if result.returncode == 0 and os.path.exists(pem_path) and os.path.getsize(pem_path) > 0:
            break
        last_error = result.stderr
    else:
        fail(f"Could not read the distribution certificate from the p12. {last_error.strip()}")
    serial = subprocess.check_output(["openssl", "x509", "-in", pem_path, "-noout", "-serial"], text=True)
    os.remove(pem_path)
    return normalize_serial(serial.split("=", 1)[-1])


def serial_from_der(der: bytes) -> str:
    path = "/tmp/hablo-asc-cert.der"
    with open(path, "wb") as handle:
        handle.write(der)
    serial = subprocess.check_output(["openssl", "x509", "-inform", "DER", "-in", path, "-noout", "-serial"], text=True)
    os.remove(path)
    return normalize_serial(serial.split("=", 1)[-1])


def normalize_serial(value: str) -> str:
    text = value.strip().lower().replace(":", "")
    return text.lstrip("0") or "0"


def ensure_bundle_id(token: str) -> str:
    query = urllib.parse.urlencode({"filter[identifier]": BUNDLE_ID, "limit": 5})
    found = follow(token, f"/v1/bundleIds?{query}")
    for item in found:
        if (item.get("attributes") or {}).get("identifier") == BUNDLE_ID:
            print(f"Bundle id exists: {item['id']}")
            return item["id"]
    status, payload = api(token, "POST", "/v1/bundleIds", {
        "data": {
            "type": "bundleIds",
            "attributes": {
                "identifier": BUNDLE_ID,
                "name": "Hablo",
                "platform": "IOS",
            },
        }
    })
    if status >= 400:
        fail("Could not create the bundle id. The API key needs permission to manage identifiers.")
    bundle_id = payload["data"]["id"]
    print(f"Created bundle id {BUNDLE_ID} ({bundle_id})")
    return bundle_id


def require_existing_app(token: str) -> str:
    """Use the app Alex already created. This key cannot create app records."""
    query = urllib.parse.urlencode({"filter[bundleId]": BUNDLE_ID, "limit": 5})
    found = follow(token, f"/v1/apps?{query}")
    matches = [
        item for item in found
        if (item.get("attributes") or {}).get("bundleId") == BUNDLE_ID
    ]
    if not matches:
        fail(
            f"No App Store Connect app for {BUNDLE_ID}. "
            "This API key cannot create apps (POST /v1/apps returns 403). "
            f"The record should already exist as '{APP_STORE_NAME}', Apple ID {APPLE_APP_ID}."
        )
    app = matches[0]
    attributes = app.get("attributes") or {}
    name = attributes.get("name") or ""
    resource_id = app["id"]
    print(f"Using existing app '{name}' (resource {resource_id}, bundle {BUNDLE_ID}).")
    print(f"Expected App Store name '{APP_STORE_NAME}', Apple ID {APPLE_APP_ID}.")
    if name != APP_STORE_NAME:
        print(f"App Store name is '{name}'. Continuing because the bundle id matches.")
    if resource_id == APPLE_APP_ID:
        print(f"Resource id matches Apple ID {APPLE_APP_ID}.")
    return resource_id


def invite_alex(token: str, app_resource_id: str) -> None:
    """Best-effort. A failure here must not block the upload."""
    try:
        _invite_alex(token, app_resource_id)
    except SystemExit:
        print("Could not list App Store Connect users. Skipping the internal tester invite.")
    except Exception as error:
        print(f"Internal tester invite failed ({error}). The upload can still proceed.")


def _invite_alex(token: str, app_resource_id: str) -> None:
    try:
        users = follow(token, "/v1/users?limit=200")
    except SystemExit:
        print("Could not list App Store Connect users. Skipping the internal tester invite.")
        return
    alex = None
    for user in users:
        attributes = user.get("attributes") or {}
        first = str(attributes.get("firstName") or "").strip().lower()
        last = str(attributes.get("lastName") or "").strip().lower()
        if first == "alex" and last == "cabasso":
            alex = user
            break
    if alex is None:
        print("No App Store Connect user named Alex Cabasso. Skipping the internal tester invite.")
        return
    email = (alex.get("attributes") or {}).get("username")
    if not email:
        print(f"User {alex['id']} has no username. Skipping the internal tester invite.")
        return
    print(f"Found App Store Connect user Alex Cabasso ({email}).")
    group_id = internal_group(token, app_resource_id)
    if not group_id:
        return
    status, payload = api(token, "POST", "/v1/betaTesters", {
        "data": {
            "type": "betaTesters",
            "attributes": {
                "email": email,
                "firstName": "Alex",
                "lastName": "Cabasso",
            },
            "relationships": {
                "betaGroups": {"data": [{"type": "betaGroups", "id": group_id}]},
            },
        }
    })
    if status < 400:
        print(f"Added {email} to the internal TestFlight group.")
        return
    if status == 409:
        print(f"{email} is already a TestFlight tester.")
        return
    print(f"Could not add {email} as an internal tester (HTTP {status}). The upload can still proceed.")
    detail = json.dumps(payload)
    if len(detail) > 800:
        detail = detail[:800]
    print(detail)


def internal_group(token: str, app_resource_id: str) -> str | None:
    query = urllib.parse.urlencode({"filter[app]": app_resource_id, "limit": 20})
    status, payload = api(token, "GET", f"/v1/betaGroups?{query}")
    if status >= 400:
        print(f"Could not list TestFlight groups (HTTP {status}).")
        return None
    groups = payload.get("data") or []
    for group in groups:
        if (group.get("attributes") or {}).get("name") == "Internal":
            print(f"Using TestFlight group Internal ({group['id']}).")
            return group["id"]
    if groups:
        chosen = groups[0]
        print(f"Using TestFlight group {(chosen.get('attributes') or {}).get('name')} ({chosen['id']}).")
        return chosen["id"]
    status, payload = api(token, "POST", "/v1/betaGroups", {
        "data": {
            "type": "betaGroups",
            "attributes": {"name": "Internal", "feedbackEnabled": True},
            "relationships": {
                "app": {"data": {"type": "apps", "id": app_resource_id}},
            },
        }
    })
    if status >= 400:
        print(f"Could not create an internal TestFlight group (HTTP {status}).")
        return None
    group_id = payload["data"]["id"]
    print(f"Created TestFlight group Internal ({group_id}).")
    return group_id


def matching_certificate(token: str, serial: str) -> str:
    certificates = follow(token, "/v1/certificates?filter[certificateType]=DISTRIBUTION&limit=20")
    if not certificates:
        certificates = follow(token, "/v1/certificates?limit=50")
    for item in certificates:
        attributes = item.get("attributes") or {}
        if str(attributes.get("certificateType", "")).upper() not in {"DISTRIBUTION", "IOS_DISTRIBUTION"} and "DISTRIBUTION" not in str(attributes.get("certificateType", "")).upper():
            if attributes.get("certificateType") not in (None, ""):
                continue
        content = attributes.get("certificateContent")
        if not content:
            status, payload = api(token, "GET", f"/v1/certificates/{item['id']}")
            if status >= 400:
                continue
            content = (payload.get("data") or {}).get("attributes", {}).get("certificateContent")
        if not content:
            continue
        if serial_from_der(base64.b64decode(content)) == serial:
            print(f"Matched distribution certificate {item['id']} ({attributes.get('name')})")
            return item["id"]
    fail(
        "No App Store Connect distribution certificate matches this p12. "
        "Use the same IOS_DIST_CERT_P12_BASE64 secret as the tv-remote repository."
    )
    return ""


def ensure_profile(token: str, bundle_resource_id: str, certificate_id: str) -> dict:
    query = urllib.parse.urlencode({"filter[name]": PROFILE_NAME, "limit": 10})
    existing = follow(token, f"/v1/profiles?{query}")
    for item in existing:
        if (item.get("attributes") or {}).get("name") != PROFILE_NAME:
            continue
        status, payload = api(token, "GET", f"/v1/profiles/{item['id']}?include=certificates")
        included = payload.get("included") or []
        cert_ids = [entry["id"] for entry in included if entry.get("type") == "certificates"]
        state = (payload.get("data") or {}).get("attributes", {}).get("profileState")
        if certificate_id in cert_ids and state == "ACTIVE":
            print(f"Reusing profile {item['id']}")
            return payload["data"]
        print(f"Replacing profile {item['id']} (state {state})")
        api(token, "DELETE", f"/v1/profiles/{item['id']}")
    status, payload = api(token, "POST", "/v1/profiles", {
        "data": {
            "type": "profiles",
            "attributes": {
                "name": PROFILE_NAME,
                "profileType": "IOS_APP_STORE",
            },
            "relationships": {
                "bundleId": {"data": {"type": "bundleIds", "id": bundle_resource_id}},
                "certificates": {"data": [{"type": "certificates", "id": certificate_id}]},
            },
        }
    })
    if status >= 400:
        fail("Could not create the App Store provisioning profile.")
    print(f"Created profile {PROFILE_NAME}")
    return payload["data"]


def install_profile(profile: dict) -> None:
    attributes = profile.get("attributes") or {}
    content = attributes.get("profileContent")
    if not content:
        fail("ASC did not return profile content.")
    blob = base64.b64decode(content)
    info = plistlib.loads(subprocess.check_output(["security", "cms", "-D", "-i", "/dev/stdin"], input=blob))
    uuid = info.get("UUID")
    name = info.get("Name")
    app_id = (info.get("Entitlements") or {}).get("application-identifier")
    if name != PROFILE_NAME or not uuid:
        fail(f"Installed profile did not match. name={name!r} uuid={uuid!r}")
    expected_suffix = BUNDLE_ID
    if not str(app_id).endswith(expected_suffix):
        fail(f"Profile application identifier {app_id!r} is not {BUNDLE_ID}.")
    directory = os.path.expanduser("~/Library/MobileDevice/Provisioning Profiles")
    os.makedirs(directory, mode=0o700, exist_ok=True)
    path = os.path.join(directory, f"{uuid}.mobileprovision")
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, stat.S_IRUSR | stat.S_IWUSR)
    try:
        os.write(fd, blob)
    finally:
        os.close(fd)
    print(f"Installed profile {name} ({uuid}) for {app_id}")
    github_env = os.environ.get("GITHUB_ENV")
    if github_env:
        with open(github_env, "a", encoding="utf-8") as handle:
            handle.write(f"PROFILE_NAME={name}\n")
            handle.write(f"PROFILE_UUID={uuid}\n")
            handle.write(f"PROFILE_PATH={path}\n")


def wait_for_build(token: str, app_resource_id: str, version: str) -> dict | None:
    query = urllib.parse.urlencode({
        "filter[app]": app_resource_id,
        "filter[version]": version,
        "limit": 5,
    })
    for attempt in range(1, 17):
        status, payload = api(token, "GET", f"/v1/builds?{query}")
        if status < 400:
            builds = payload.get("data") or []
            if builds:
                print(f"Found build {version}: {builds[0]['id']}")
                return builds[0]
        print(f"Build {version} is not listed yet (attempt {attempt}).")
        time.sleep(15)
    return None


def attach_build() -> None:
    """Add this upload to the Internal group. Failure must not undo a successful upload."""
    try:
        token = make_jwt(os.environ["ASC_KEY_PATH"], os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"])
        version = os.environ["BUILD_NUMBER"]
        app_resource_id = require_existing_app(token)
        build = wait_for_build(token, app_resource_id, version)
        if build is None:
            print(f"Build {version} was uploaded, but the API has not listed it yet. Attach it to Internal in App Store Connect if it does not show up.")
            return
        group_id = internal_group(token, app_resource_id)
        if not group_id:
            print(f"Build {version} was uploaded. No TestFlight group was available to attach it.")
            return
        status, payload = api(token, "POST", f"/v1/betaGroups/{group_id}/relationships/builds", {
            "data": [{"type": "builds", "id": build["id"]}],
        })
        if status < 400 or status == 409:
            print(f"Attached build {version} to TestFlight group {group_id}.")
            return
        print(f"Could not attach build {version} (HTTP {status}). The upload itself succeeded.")
        print(json.dumps(payload)[:800])
    except Exception as error:
        print(f"Could not attach the build ({error}). The upload itself succeeded.")


def prepare() -> None:
    key_path = os.environ["ASC_KEY_PATH"]
    key_id = os.environ["ASC_KEY_ID"]
    issuer_id = os.environ["ASC_ISSUER_ID"]
    p12_path = os.environ["IOS_DIST_CERT_P12_PATH"]
    password = os.environ["IOS_DIST_CERT_PASSWORD"]
    token = make_jwt(key_path, key_id, issuer_id)
    serial = cert_serial_from_p12(p12_path, password)
    print(f"Distribution certificate serial {serial}")
    bundle_resource_id = ensure_bundle_id(token)
    app_resource_id = require_existing_app(token)
    certificate_id = matching_certificate(token, serial)
    profile = ensure_profile(token, bundle_resource_id, certificate_id)
    install_profile(profile)
    invite_alex(token, app_resource_id)


def self_test() -> None:
    work = "/tmp/hablo-asc-self-test"
    os.makedirs(work, exist_ok=True)
    key = os.path.join(work, "key.pem")
    pub = os.path.join(work, "pub.pem")
    subprocess.check_call(["openssl", "ecparam", "-name", "prime256v1", "-genkey", "-noout", "-out", key])
    subprocess.check_call(["openssl", "ec", "-in", key, "-pubout", "-out", pub], stdout=subprocess.DEVNULL)
    message = b"hablo-signature-check"
    der = subprocess.check_output(["openssl", "dgst", "-sha256", "-sign", key], input=message)
    raw = der_ecdsa_to_raw(der)
    if len(raw) != 64:
        fail("raw signature length")
    rebuilt = raw_ecdsa_to_der(raw)
    signature = os.path.join(work, "sig.der")
    with open(signature, "wb") as handle:
        handle.write(rebuilt)
    verified = subprocess.run(
        ["openssl", "dgst", "-sha256", "-verify", pub, "-signature", signature],
        input=message,
        check=False,
    )
    if verified.returncode != 0:
        fail("ECDSA signature did not verify")
    token = make_jwt(key, "KEYID", "issuer-id")
    parts = token.split(".")
    if len(parts) != 3 or not parts[2]:
        fail("jwt shape")
    if normalize_serial("00:AB:0C") != "ab0c":
        fail("serial normalize")
    print("prepare_asc self-test passed")


def main() -> None:
    if "--self-test" in sys.argv:
        self_test()
        return
    if "--attach-build" in sys.argv:
        attach_build()
        return
    prepare()


if __name__ == "__main__":
    main()
