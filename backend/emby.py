# JUKEBÜX – © 2026 Lomi0n. PolyForm Strict License 1.0.0 (siehe LICENSE).
"""Verbindung zu einem Emby-Server: Anmeldung, Mediathek, Wiedergabe-Adressen und Weiterleitung.

Das Zugriffstoken bleibt auf dem Server. Oberfläche und Fernbedienung sprechen nur mit /api/emby/…
in main.py; Bild, Ton und Cover holt die Jukebox selbst bei Emby ab.
"""
import json
import re
import urllib.error
import urllib.parse
import urllib.request

ID_PATTERN = r"^[0-9A-Za-z-]{1,64}$"
CLIENT = "Jukebuex"
CHUNK = 128 * 1024
PAGE = 48
VIDEO_TYPES = "Movie,MusicVideo,Video"
# Klein halten: reicht für den Jukebox-Bildschirm und schont Emby-Server und Leitung (auch übers Internet).
# Was darüber liegt, wandelt Emby um.
MAX_BITRATE = 1_000_000            # Bild und Ton zusammen, Bit pro Sekunde
MAX_SIZE = (854, 480)


class EmbyError(Exception):
    """Fehler mit einer Meldung, die so in der Oberfläche stehen darf."""

    def __init__(self, message, status=502):
        super().__init__(message)
        self.status = status


class NoRedirect(urllib.request.HTTPRedirectHandler):
    """Anfragen mit Token nie auf eine andere Adresse umleiten lassen."""

    def redirect_request(self, *args, **kwargs):
        return None


_opener = urllib.request.build_opener(NoRedirect)


# Was Chrome selbst abspielen kann. Alles andere wandelt der Emby-Server um (HLS mit H.264/AAC).
DEVICE_PROFILE = {
    "Name": CLIENT,
    "MaxStreamingBitrate": MAX_BITRATE,
    "MaxStaticBitrate": MAX_BITRATE,
    "MusicStreamingTranscodingBitrate": 256_000,
    "DirectPlayProfiles": [
        {"Type": "Video", "Container": "mp4,m4v", "VideoCodec": "h264,vp9,av1", "AudioCodec": "aac,mp3,opus,flac"},
        {"Type": "Video", "Container": "webm", "VideoCodec": "vp8,vp9,av1", "AudioCodec": "opus,vorbis"},
        {"Type": "Audio", "Container": "mp3", "AudioCodec": "mp3"},
        {"Type": "Audio", "Container": "flac", "AudioCodec": "flac"},
        {"Type": "Audio", "Container": "m4a,mp4,aac", "AudioCodec": "aac"},
        {"Type": "Audio", "Container": "ogg,opus,webm", "AudioCodec": "opus,vorbis,flac"},
        {"Type": "Audio", "Container": "wav"},
    ],
    "TranscodingProfiles": [
        {"Type": "Video", "Container": "ts", "Protocol": "hls", "VideoCodec": "h264", "AudioCodec": "aac",
         "Context": "Streaming", "MaxAudioChannels": "2", "MinSegments": 1, "BreakOnNonKeyFrames": False},
        {"Type": "Audio", "Container": "ts", "Protocol": "hls", "AudioCodec": "aac",
         "Context": "Streaming", "MaxAudioChannels": "2", "MinSegments": 1},
    ],
    "CodecProfiles": [
        # 10-Bit-H.264 kann Chrome nicht
        {"Type": "Video", "Codec": "h264", "Conditions": [
            {"Condition": "LessThanEqual", "Property": "VideoBitDepth", "Value": "8", "IsRequired": False}]},
    ],
    "ResponseProfiles": [],
    "SubtitleProfiles": [],
}


def normalize_url(value):
    """«192.168.1.20» -> «http://192.168.1.20:8096»; mit http(s):// gilt die Adresse, wie sie ist."""
    value = value.strip().rstrip("/")
    typed_scheme = re.match(r"^https?://", value, re.I)
    try:
        parts = urllib.parse.urlsplit(value if typed_scheme else f"http://{value}")
        host, port = parts.hostname, parts.port
    except ValueError:
        host = port = None
    if not host or not re.fullmatch(r"[\w.:-]+", host) or parts.username or parts.password:
        raise EmbyError("Das ist keine gültige Server-Adresse (z. B. 192.168.1.20 oder http://192.168.1.20:8096).", 400)
    if not port and not typed_scheme:
        port = 8096
    host = f"[{host}]" if ":" in host else host
    path = re.sub(r"/(web|emby)(/.*)?$", "", parts.path.rstrip("/"), flags=re.I)   # aus dem Browser kopiert
    if not re.fullmatch(r"[\w./~-]*", path):
        raise EmbyError("Das ist keine gültige Server-Adresse.", 400)
    return f"{parts.scheme.lower()}://{host}{f':{port}' if port else ''}{path}"


class Emby:
    def __init__(self, url, token="", user_id="", device_id="jukebuex", version="1.0"):
        self.url = (url or "").rstrip("/")
        self.token = token or ""
        self.user_id = user_id or ""
        self.device_id = device_id
        self.version = version

    @property
    def configured(self):
        return bool(self.url and self.token and self.user_id)

    # ---------- Anfragen ----------

    def headers(self):
        headers = {"X-Emby-Authorization": f'Emby Client="{CLIENT}", Device="{CLIENT}", '
                                           f'DeviceId="{self.device_id}", Version="{self.version}"',
                   "Accept": "application/json"}
        if self.token:
            headers["X-Emby-Token"] = self.token
        return headers

    def open(self, path, params=None, body=None, method=None, headers=None, timeout=12):
        query = f"?{urllib.parse.urlencode(params)}" if params else ""
        request = urllib.request.Request(f"{self.url}/emby{path}{query}", method=method,
                                         headers={**self.headers(), **(headers or {})})
        if body is not None:
            request.data = json.dumps(body).encode()
            request.add_header("Content-Type", "application/json")
        return _opener.open(request, timeout=timeout)

    def call(self, path, params=None, body=None, method=None):
        try:
            with self.open(path, params, body, method) as response:
                raw = response.read()
            return json.loads(raw) if raw.strip() else None
        except urllib.error.HTTPError as error:
            error.close()
            if error.code == 401:
                raise EmbyError("Die Emby-Anmeldung ist abgelaufen. Bitte in der Einrichtung neu anmelden.")
            if error.code in (403, 404):
                raise EmbyError("Auf dem Emby-Server nicht gefunden oder nicht freigegeben.", 404)
            raise EmbyError(f"Emby-Fehler {error.code}.")
        except (OSError, ValueError):
            raise EmbyError("Der Emby-Server ist nicht erreichbar.")

    # ---------- Anmeldung ----------

    def login(self, username, password):
        """Meldet sich an und liefert den Anzeigenamen. Das Passwort wird nicht aufbewahrt."""
        try:
            # Ohne Token: hier darf umgeleitet werden (z. B. http -> https), gemerkt wird das Ziel
            with urllib.request.urlopen(f"{self.url}/emby/System/Info/Public", timeout=8) as response:
                info = json.loads(response.read())
                final = response.geturl()
            if not isinstance(info, dict) or not info.get("Id"):
                raise ValueError
        except (OSError, ValueError):
            raise EmbyError("Unter dieser Adresse antwortet kein Emby-Server. Stimmen Adresse und Port (meist 8096)?")
        self.url = re.sub(r"/emby/System/Info/Public.*$", "", final, flags=re.I)
        try:
            with self.open("/Users/AuthenticateByName", body={"Username": username, "Pw": password}) as response:
                result = json.loads(response.read())
            self.token, self.user_id = result["AccessToken"], result["User"]["Id"]
        except urllib.error.HTTPError as error:
            error.close()
            if error.code in (400, 401, 403):
                raise EmbyError("Emby hat Benutzername oder Passwort abgelehnt.", 400)
            raise EmbyError(f"Emby-Fehler {error.code}.")
        except (OSError, ValueError, KeyError, TypeError):
            raise EmbyError("Der Emby-Server hat unerwartet geantwortet.")
        return result["User"].get("Name") or username

    def logout(self):
        try:
            self.call("/Sessions/Logout", method="POST")
        except EmbyError:
            pass   # Server weg: Token wird hier trotzdem vergessen

    # ---------- Mediathek ----------

    def items(self, types, query="", start=0, limit=PAGE, sort="SortName", **extra):
        params = {"Recursive": "true", "IncludeItemTypes": types, "StartIndex": start, "Limit": limit,
                  "SortBy": sort, "SortOrder": "Ascending", "IsMissing": "false",
                  "Fields": "ProductionYear,ChildCount,RecursiveItemCount", "EnableUserData": "false", **extra}
        if query:
            params["SearchTerm"] = query
        data = self.call(f"/Users/{self.user_id}/Items", params) or {}
        return data.get("Items") or [], data.get("TotalRecordCount") or 0

    def browse(self, kind, query="", start=0):
        """Eine Seite der Mediathek. kind: video | series | album | playlist | song | episode"""
        types = {"video": VIDEO_TYPES, "series": "Series", "album": "MusicAlbum", "playlist": "Playlist",
                 "song": "Audio", "episode": "Episode"}[kind]
        items, total = self.items(types, query, start)
        convert = collection if kind in ("series", "album", "playlist") else track
        return {"items": [convert(item) for item in items], "total": total, "next": start + len(items)}

    def collection(self, kind, item_id):
        meta = self.call(f"/Users/{self.user_id}/Items/{item_id}") or {}
        fields = {"UserId": self.user_id, "Fields": "ProductionYear", "Limit": 1000}
        if kind == "playlist":
            items = (self.call(f"/Playlists/{item_id}/Items", fields) or {}).get("Items") or []
        elif kind == "series":
            items = (self.call(f"/Shows/{item_id}/Episodes", {**fields, "IsMissing": "false"}) or {}).get("Items") or []
        else:
            items, _ = self.items("Audio", limit=1000, sort="ParentIndexNumber,IndexNumber,SortName", ParentId=item_id)
        info = collection(meta)
        return {"name": info["name"], "subtitle": info["artist"], "image": info["image"],
                "tracks": [track(i) for i in items if i.get("MediaType") in ("Audio", "Video")]}

    # ---------- Wiedergabe ----------

    def playback(self, item_id):
        """Klärt mit Emby, ob Chrome die Datei direkt spielt. Liefert (path, params, hls, session)."""
        info = self.call(f"/Items/{item_id}/PlaybackInfo",
                         {"UserId": self.user_id, "StartTimeTicks": 0, "IsPlayback": "true", "AutoOpenLiveStream": "true",
                          "MaxStreamingBitrate": MAX_BITRATE},
                         {"DeviceProfile": DEVICE_PROFILE}) or {}
        sources = info.get("MediaSources") or []
        if not sources:
            raise EmbyError("Emby kann diesen Titel nicht abspielen.")
        source, session = sources[0], info.get("PlaySessionId") or ""
        if source.get("SupportsDirectPlay") or source.get("SupportsDirectStream") and not source.get("TranscodingUrl"):
            media = "Audio" if not any(s.get("Type") == "Video" and s.get("Codec") not in ("mjpeg", "png")
                                       for s in source.get("MediaStreams") or []) else "Videos"
            return (f"/{media}/{item_id}/stream", {"static": "true", "MediaSourceId": source["Id"],
                                                  "PlaySessionId": session, "DeviceId": self.device_id}, False, session)
        if not source.get("TranscodingUrl"):
            raise EmbyError("Emby kann diesen Titel nicht umwandeln.")
        parts = urllib.parse.urlsplit(source["TranscodingUrl"])
        params = [(k, v) for k, v in urllib.parse.parse_qsl(parts.query) if k.lower() != "api_key"]
        if any(k.lower() == "videocodec" for k, _ in params):
            params += [("MaxWidth", MAX_SIZE[0]), ("MaxHeight", MAX_SIZE[1])]
        return re.sub(r"^/emby(?=/)", "", parts.path, flags=re.I), params, True, session

    def ping(self, session):
        """Lebenszeichen, damit Emby die laufende Umwandlung nicht aufräumt (z. B. bei Pause)."""
        try:
            self.call("/Sessions/Playing/Ping", {"PlaySessionId": session}, method="POST")
        except EmbyError:
            pass

    def stop_encoding(self, session):
        """Laufende Umwandlung auf dem Emby-Server beenden."""
        try:
            self.call("/Videos/ActiveEncodings", {"DeviceId": self.device_id, "PlaySessionId": session}, method="DELETE")
        except EmbyError:
            pass


# ---------- Emby-Einträge in Jukebox-Titel umwandeln ----------

def image_url(item):
    tags = item.get("ImageTags") or {}
    options = [(item.get("Id"), "Primary", tags.get("Primary")),
               (item.get("AlbumId"), "Primary", item.get("AlbumPrimaryImageTag")),
               (item.get("Id"), "Thumb", tags.get("Thumb")),
               (item.get("SeriesId"), "Primary", item.get("SeriesPrimaryImageTag"))]
    for item_id, kind, tag in options:
        if item_id and tag:
            return f"/api/emby/image/{item_id}?kind={kind}&tag={urllib.parse.quote(str(tag))}"
    return None


def track(item):
    kind = item.get("Type")
    artists = ", ".join(item.get("Artists") or []) or item.get("AlbumArtist")
    year = item.get("ProductionYear")
    if kind == "Episode":
        season, number = item.get("ParentIndexNumber"), item.get("IndexNumber")
        code = f"S{season}:E{number}" if season is not None and number is not None else None
        artist = " · ".join(filter(None, [item.get("SeriesName"), code])) or "Serie"
    elif kind == "Movie":
        artist = f"Film · {year}" if year else "Film"
    else:
        artist = artists or (f"Video · {year}" if year else "Video" if item.get("MediaType") == "Video" else "Unbekannter Interpret")
    ticks = item.get("RunTimeTicks")
    return {"id": item["Id"], "ref": item["Id"], "source": "emby",
            "kind": "audio" if item.get("MediaType") == "Audio" else "musicvideo" if kind == "MusicVideo" else "video",
            "title": item.get("Name") or "Ohne Titel", "artist": artist, "album": item.get("Album"),
            "duration": round(ticks / 10_000_000) if ticks else None, "image": image_url(item)}


def collection(item):
    kind = {"MusicAlbum": "album", "Series": "series"}.get(item.get("Type"), "playlist")
    year = item.get("ProductionYear")
    who = item.get("AlbumArtist") or ", ".join(item.get("Artists") or [])
    label = {"album": who or "Album", "series": "Serie", "playlist": "Playlist"}[kind]
    return {"id": item.get("Id"), "type": kind, "name": item.get("Name") or "Ohne Titel",
            "artist": f"{label} · {year}" if year else label, "image": image_url(item)}


# ---------- Weiterleitung ----------

# Nur Medien-Endpunkte; Emby-Verwaltung ist über die Weiterleitung nicht erreichbar
MEDIA_PATH = re.compile(r"^(videos|audio)/[0-9A-Za-z-]+/(?!.*\.\.)[\w./-]+$", re.I)
PASS_HEADERS = ("Content-Type", "Content-Length", "Content-Range", "Accept-Ranges", "Last-Modified", "ETag")


def clean_playlist(text):
    """HLS-Liste: Token entfernen und Adressen auf dem Emby-Server auf die Weiterleitung umschreiben."""
    text = re.sub(r"([?&])api_key=[^&\s\"]*&?", r"\1", text, flags=re.I)
    text = re.sub(r"[?&](?=[\s\"]|$)", "", text)
    return re.sub(r"(?im)(^|\")(?:https?://[^/\s\"]+)?(?:/[\w./~-]*?)?/(?=(?:videos|audio)/)", r"\1/api/emby/media/", text)


def chunks(response):
    try:
        while data := response.read(CHUNK):
            yield data
    except OSError:
        return     # Verbindung zu Emby abgebrochen: der Player meldet es selbst
    finally:
        response.close()
