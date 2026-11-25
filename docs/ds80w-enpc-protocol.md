# Epson DS-80W ENPC protocol — interface reference (Wi-Fi + USB)

How the DS-80W's network interface is read and configured over Epson's ENPC
protocol (EpsonNet Protocol) — the mechanism behind "set the scanner's Wi-Fi
from our own code", and the surrounding capability surface. This is a durable
reference for the `scan-cli` / app provisioning code, not a one-off note. This
covers configuring the scanner; the separate ESC/I-2 scan protocol is not in
scope here.

Scope: the ENPC frame, both transports (Wi-Fi Direct UDP 3289 and USB), the
Wi-Fi provisioning sequence (proven end to end), and the full function
inventory. Derived from live exchanges on the DS-80W plus static analysis of
Epson's own EpsonNet Setup library (`ENSL.bundle`) and its field schema
(`enres200.dat`, "ENCM").

No Wi-Fi password, serial number, MAC address or scanner-specific identifier
appears in this file (issue #4 acceptance #3). `<MAC>` is the scanner's 6-byte
hardware address; `DIRECT-xx-EPSON-XXXXXX` its Wi-Fi Direct SSID;
`192.168.223.1` its fixed address on that network.

Every claim is tagged: **[live]** observed on the DS-80W over the wire;
**[static]** read from Epson's library by disassembly plus the ENCM field
schema; **[convention]** Epson's usual values, neither observed nor in the
binary.

## The ENPC frame

**[live]** **[static]** Every ENPC packet — on UDP 3289 and tunnelled over USB —
is a 14-byte header plus payload:

```
"EPSON" (5)  type (1)  devtype (1)  devnum (1)  function (2, BE)  result (2, BE)  length (2, BE)  payload (length)
```

- **type** is one ASCII byte: `Q` read, `S` set, `C` command, `I` get-support,
  `P` probe. Replies echo the request's type, lower-cased.
- **devtype** selects the device class (see the function map): `00` is the
  network interface (NIC), `07` the cableless/Simple-AP setup class. `devnum` is
  `0`; `0xff` in a broadcast addresses any device number.
- **function** names the operation within the devtype. **result** is zero on a
  request, a status code on a reply.
- On the DS-80W every set/command payload begins with the scanner's 6-byte MAC,
  then the function's fields.

**Result-code semantics [live]:** `0xffff` = error/unsupported; `0x0000`,
`0xe000`, `0x2000` are all "OK". A reply only echoes the request's type and
function, so the header alone does not prove the function is supported — judge by
the result code.

**Field serialization** (from `CENPCField::MakePacket` and the library's type
tables) **[static]**: `Byte`=1; `UShort`=2 BE; `LEUShort`=2 LE;
`ULong`/`UInt32`=4 BE; `MACAddress`=6; `IPV4Address`=4; `String`/`ByteArray`=a
fixed size, zero-padded; `VarByteArray`=`[2-byte BE length][bytes]`;
`VarByteArrayBytePrefix`=`[1-byte length][bytes]`;
`VarString`/`VarStringBytePrefix` the string equivalents. All multi-byte
integers are big-endian.

## Transport 1 — Wi-Fi Direct (UDP 3289)

**[live]** With a host joined to the scanner's Wi-Fi Direct AP
`DIRECT-xx-EPSON-XXXXXX`, the scanner answers ENPC on UDP port 3289 at
`192.168.223.1` (TCP 80 web config and 1865 scan are also open). Plaintext `Q`,
`S` and `C` packets all work here — this is the transport used for provisioning
from a phone or box. UDP replies are intermittent; every send must be retried
until its result code comes back (see the sequence below).

## Transport 2 — USB (interface 1, "EPSON Utility")

**[static]** (framing) with **[live]** USB-layer acknowledgements. The same ENPC
frames ride a vendor bulk channel on USB, so the provisioning sequence is
transport-independent. Source: `CUSBConnectionNonD4` / `CUSBDriverWrapper` in
`ENSL.bundle`.

**Channel.** The DS-80W enumerates as a composite device (`04b8:0166`).
Interface 0 is "EPSON Scanner" (ESC/I-2, the scan path). **Interface 1 is "EPSON
Utility"** (class `0xff`, subclass `0xaa`, protocol `0x01`), bulk **OUT `0x04`** /
**IN `0x85`** (live-confirmed). Claim interface 1 yourself; the library's open
does no claim beyond a plug-in call. Each ENPC request is init + dummy flush +
one END4 data frame, then the reply is read; the init and dummy are re-sent for
every transaction.

**Per-request wire sequence** (byte for byte):

1. **Exit packet mode** — one raw bulk-OUT of 27 bytes (verified against the
   binary; the trailing pad is five TAB bytes, `0x09`, not spaces):
   ```
   00 00 00 1b 01 40 45 4a 4c 20 31 32 38 34 2e 34 0a 40 45 4a 4c 09 09 09 09 09 0a
                 "@EJL 1284.4\n"                        "@EJL" + 5×TAB + "\n"
   ```
   The first five bytes are a 1284.4 header (PSID 0, SSID 0, length `0x001b`,
   credit 1). The scanner replies `00 00 00 0a 00 00 00 00 80 00` = `[BE32
   length][status]`; the library does not read this reply, so drain the IN
   endpoint before reading the END4 reply (see verify points).

2. **Dummy flush** (`WriteDummyData`) — **DDS** bytes of `0x11`, sent in
   ≤256-byte bulk-OUT writes. **DDS is not a constant**: it is the hex value of
   the `DDS:` field in the scanner's IEEE-1284 device ID string
   (`MFG:EPSON;CMD:…END4…;MDL:DS-80W;…;DDS:xxxx;`). Read the device ID (printer-
   class `GET_DEVICE_ID`, `bmRequestType 0xA1 bRequest 0 wValue 0
   wIndex=(intf<<8)|alt`) and use its DDS; a NonD4 device with DDS=0 is rejected
   by the library. Fallback **512** **[live]** — the init was ack'd with a
   512-byte flush.

3. **Data frame** (`WriteData`) — the ENPC frame wrapped as END4, chunked into
   ≤256-byte bulk-OUT writes with the header on the first chunk only:
   ```
   "END4" (4)  seq=0x21 (1)  cmd (1)  BE32(datalen+14)  00 00 08 00  <ENPC frame>
   ```
   - **seq is a constant `0x21`** (set once in the constructor, never
     incremented; the reply must carry the same value). Earlier live tests that
     used seq 0 were likely ignored for this reason.
   - **cmd** is the "this write completes the request" flag: `0x01` for a
     single-frame request (the normal case), `0x00` on non-final frames of a
     multi-frame request. ENPC requests here are small (<256 B), so use one frame
     with `cmd=0x01`.
   - The length is `datalen + 14` and **includes** the 14-byte ENPC header;
     there is no extra length prefix. `00 00 08 00` is a constant.

4. **Read the reply** (`Read`) — bulk-IN reads of up to `0x800` bytes. First skip
   any status blocks, then parse the END4 reply, reassembling the payload over
   as many reads as needed until the last-frame flag:
   - **`@BDC ST\r\n`** (9 bytes) — a status block; its body runs to the first
     `0xFF`, skip through it.
   - **`@BDC ST2\r\n`** (10 bytes) — followed by a 2-byte **little-endian**
     length and that many body bytes; skip all of it.
   - then the reply frame:
     `"END4" | seq (must == 0x21) | flag (bit0 = last frame) | BE32(L) | payload`.
     `L` includes the 10-byte reply header (reply headers have no `00 00 08 00`
     field). Concatenate payloads until `flag.bit0` is set — the result is the
     ENPC reply frame.

**USB status [live] / [static]:** the write side is proven to the USB-ACK level
(the init ack, and a response to the data frame) and the framing above is read
directly from the library. Two points still want a live check (neither blocks
implementation): the exact **DDS** count (use the device ID; fallback 512), and
confirming the caller passes **cmd=1** for a one-frame request. The reply parser
and the dummy/re-sync behaviour had not yet been exercised end to end on the
(flaky, auto-sleeping) device at the time of writing.

## The Wi-Fi provisioning sequence (cableless / Simple-AP) — proven end to end

**[live]** **[static]** Setting the station Wi-Fi from a host on the scanner's
DIRECT- AP needs **no cryptography** — three plaintext ENPC packets inside one
lock transaction. Encryption in ENPC is decided per packet format, and in the
ENCM the `forceEncrypts` flag is on exactly one function (`00/0x0052`, SNMP), not
on the cableless functions. Proven end to end: the scanner joined the operator's
iPhone hotspot and the iPhone's Epson app then scanned over it.

**1. Unlock** — `S` devtype `00` function `0x0100`
(`CEFWCablelessSetupManager::unlockTargetDevice`).
Payload `<MAC> | LockMode=0xf0 | LockTimeout=0x003c`. `0xf0` opens the
transaction; timeout is seconds (60). Expect `result=0x2000`.

**2. Write station Wi-Fi** — `C` devtype `07` function `0x0010`
(`CablelessSetupSetDetailWirelessLAN` → `setDetailTargetDevice`), plaintext.
Field order and widths from `setDetailTargetDevice`:

| field | type / width | value |
|-------|-------------|-------|
| STAMode | Byte | `01` (station) **[live]** |
| Channel | Byte | `0x0b` (11) **[static]**, accepted live |
| SSID | ByteArray, 32, zero-padded | target network name, literal UTF-8 |
| SecurityMode | Byte | `0x04` WPA2-PSK **[live]**; `0x00` open **[live]** |
| SecurityPassword | `VarByteArrayBytePrefix` = `[1-byte len][ASCII]` | WPA2 passphrase; omitted when open |

Inner payload: `STAMode(1) | Channel(1) | SSID(32) | SecurityMode(1) |
[len][PSK]`. Expect `result=0x0000` (staged). The 1-byte password prefix is
**[live]**-confirmed (and matches `00/0x006C.Password` in the schema).
SecurityMode `0x04` (WPA2-PSK) and `0x00` (open) are **[live]**; `0x01` WEP64 and
`0x02` WEP128 are **[static]** (the SecurityType→SecurityMode mapping is in
`setDetailTargetDevice`); `0x05` mixed WPA/WPA2 is **[convention]**. There is
also a `0xfe` special, emitted when STAMode is 1 **[static]**. For any non-WPA2
target, read the scanner's own `07/0x0030.SecurityMode` or
`00/0x0064.SecurityMode` and copy the byte rather than guessing.

**3. Lock (commit)** — `S` devtype `00` function `0x0100`
(`lockTargetDevice`). Payload `<MAC> | LockMode=0x01 | LockTimeout=0x003c`.
`0x01` commits. Expect `result=0x2000`. The scanner then applies the staged
config and restarts its radio on its own; there is **no reboot packet to send**
(`rebootPollingTargetDevice` is purely client-side polling). All three packets
must fit inside the LockTimeout window.

**Rules learned [live]:**
- On UDP, retry each send until its result code comes back, and confirm the
  write (`0x0000`) **before** sending the lock.
- `07/0x0010` is **write-only** (`Q` returns empty) and the stored STA list
  (`00/0x0094`) is a changing scan list, so there is no reliable read-back of the
  staged value before commit. Test with a throwaway open SSID first.
- A successful commit makes the scanner **leave DIRECT-**, so the host loses
  `192.168.223.1`. Verification is the scanner appearing on the *target*
  network, not a read-back on DIRECT-. The scanner does **not** keep Wi-Fi Direct
  while joined — re-provisioning means getting back onto DIRECT- first.

A `CablelessSetupProbe` (`C 07/0x0000`) exists in Epson's flow but was **not**
needed; the working sequence is unlock → write → lock. (`Q 07/0x0000` doubles as
a reachability check while the scanner still serves DIRECT-.)

## The apostrophe bug (why Epson's installer fails)

**[live]** Epson's own installer takes the target SSID from the host's current
Wi-Fi and stores it **XML-escaped**: a hotspot literally named `Anna's iPhone`
is written as `Anna&apos;s iPhone`. The scanner then searches for a network by
that escaped name, which does not exist, and never joins. First observed live on
the infra STA settings (`00/0x0099`) and re-confirmed in the stored STA list
(`00/0x0094`): the stored bytes contained the literal `&apos;` sequence. Our code
writes the SSID as its real UTF-8 bytes, so the scanner joins.
This is the concrete reason the own-code path matters even where the installer
could run.

## The infrastructure path (Unlock103 + mode-3 crypto) — reversed, not needed

**[static]** For completeness, and to record why it is set aside. Configuring a
scanner over a normal infrastructure network with an admin password (not over
DIRECT-) uses an encrypted path:

- **Handshake** — function `00/0x0103` ("Unlock103",
  `CENECMNIFInfo::execUnlock103WithBoron2`). Two round trips: scanner returns a
  32-byte challenge; client replies with 129 bytes (`clientPubKey(65, P-256
  uncompressed) || challenge(32) || HMAC-SHA256(adminPassword,
  pubKey||challenge)`); scanner returns its own 65-byte EC public key. The
  **AES-128 key is the first 16 bytes of the P-256 ECDH shared secret**
  (Security.framework `kSecKeyAlgorithmECDHKeyExchangeStandard`, requested size
  16 — no KDF). Reproducible with Python `cryptography`.
- **Encrypted write** — the infrastructure Wi-Fi write is **`00/0x006C`** (not
  the cableless `07/0x0010`, which is plaintext). On the encrypted path the
  **whole ENPC packet** is AES-128-CBC encrypted and sent as function `0x0104`
  (`ENCipherENPCMode3::Encrypt`), with an HMAC-SHA256. The admin password keys
  both the handshake HMAC and the envelope HMAC. Epson's default admin password
  is commonly the printed serial number (no value verified here).

**Cipher modes [static].** `CENPCPacket` has three: mode 0 (MAC + a static
`m_EncryptionCoefficientTbl`, table obfuscation), mode 2 (`CENARC4`, RC4), mode
3 (`ENCipherENPCMode3`, the ECDH/AES path above). Which applies is decided per
packet format via `IsForceEncryptMode3` AND the format's own `forceEncrypts`
flag — and in the ENCM `forceEncrypts` is attached to **only `00/0x0052`**.
Every other function on this device, the cableless Wi-Fi write included, is
plaintext.

**Mode-3 envelope byte layout [static]** (`ENCipherENPCMode3::Encrypt`; `n` =
ciphertext length). The plaintext ENPC packet is AES-128-CBC encrypted with a
random 16-byte IV, PKCS7 padding **only when `len % 16 != 0`**, and wrapped in a
71-byte (`0x47`) header:

```
[0..5]  "EPSON"      [5]    type (from pkt)   [6]    00
[7]     pkt[7] & 0x7f (0xff kept)             [8..10] 01 04  (function 0x0104)
[10..12] 00 00       [12..14] BE16(n + 0x39)  [14..20] MAC   [20] 00
[21..53] HMAC-SHA256 [53..69] IV (16)         [69..71] BE16(n)   [71..] ciphertext
```

The HMAC is `HMAC-SHA256(hmacKey, envelope[14:] with bytes 21..53 zeroed)`. Full
derivation is in the RE notes; this is the one artefact a future implementer
needs.

**Why cableless avoids all of this:** `forceEncrypts` lives only on `00/0x0052`;
the cableless functions are plaintext. This crypto model is **derived from the
binary, not exercised** — every `0x0103` probe to the live scanner returned
`0xffff`, and the function number that actually carries the Unlock103 request was
never pinned (it likely rides `0x0100`, see the function map). The only live fact
about this path is those rejections. It is kept so a later infrastructure-
provisioning need does not start from zero.

## Function map (complete inventory)

**[static]** The full ENPC `deviceType/function` inventory from the ENCM
(`enres200.dat`), with the operation→function→packetType bindings from its
`PacketList`. Function **inventory** is HIGH confidence (verbatim from ENCM
property-group ids); packetType / R-W is HIGH where the ENCM lists it inline, MED
where inferred; semantics from field names. Nothing here except `07/0x0010` and
`00/0x0100` was exercised live — read a function with `Q` before any `S`. The
inventory and the field layouts below are final (HIGH from the binary); items
marked MED are functions the ENCM details sparsely, to confirm with a live `Q`.

**deviceType legend:** `00` NIC / network interface · `01` print server · `02`
storage · `03` printer · `04` POS printer · `05` scanner / scan server · `07`
cableless (Simple-AP) setup · `0xff` broadcast (any device number).

**Operations → function / type:**

| operation | function(s) | type | R/W |
|---|---|---|---|
| Probe (discovery) | 00/0000 | P | R |
| GetSupportInformation | 00/0100 (also 00/0103) | I | R |
| CheckUnicast | 00/0010 | Q | R |
| GetListInfo (inventory) | 00/0005,0007,0008,0017,0040,0041,0110; 01/0001; 02/0000; 03/0000,0001; 04/0000; 05/0000 | Q | R |
| GetWirelessLANInfo (SSID survey) | 00/0056,0057,0058,0059 | Q | R |
| RefreshSSIDList | 00/005A | Q/C | cmd |
| GetDetail | 00/0064,0069,006B,0093,0094,0096,0080,0081; 05/0011,0013 | Q (also C) | R |
| SetDetail (infra Wi-Fi/security) | 00/006C, 0052 | S/C | **W** |
| CheckPassword | 00/0065 | C | R |
| Unlock / Lock | 00/0100 | S | **W** |
| Unlock103 / Lock103 (ECDH) | 00/0103 namespace; command fn unconfirmed (likely 00/0100) | C | **W** |
| GetPowerMgmtState | 00/0110 | Q | R |
| ExecutePowerMgmtCommand | 00/0111 | C | **W** |
| CablelessSetupProbe | 07/0000 | Q/P | R |
| CablelessGetSimpleAPInfo | 07/0030 | Q | R |
| CablelessSetup Unlock/Lock | via 00/0100 | S | **W** |
| CablelessSetupSetDetailWirelessLAN | 07/0010 | C | **W** (live) |
| CablelessSetupSetDetailStorage | 07/0020 | S/C | **W** |

**deviceType 00 — network interface:**

| fn | semantics | key fields | R/W | conf |
|---|---|---|---|---|
| 0000 | NIC basic info | name, MAC, NICType, versions | R | HIGH |
| 0005/0007 | NIC firmware / operation | HardwareType, SoftwareType, WebAssistType, NICSupport | R | HIGH |
| 0008 | topology | CurrentTopology, SupportTopology0-3 | R | HIGH |
| 0010 | **IP config** | EnableIP(B), NICAutoIP(B), IPAddress/SubnetMask/Gateway(IPV4) | R/**W** | HIGH |
| 0015 | **model string** | model name (`EPSON DS-80W`) | R | HIGH [live] |
| 0017 | IP conflict | ConflictIPAddress(IPV4) | R | HIGH |
| 0040/0040_41 | **MS-network naming** | EnableMSNetwork(B), DomainName, NodeName, GroupName | R/**W** | HIGH order / MED types |
| 0052 | community / SNMP + RF | CommunityType(WEPKeyInfo), RCThreshold, FragmentThreshold, APDensity | R/**W** — **ENCRYPTED** | — |
| 0056–0059 | ESSID survey lists | per-ESSID Name/Channel/SecurityType/Signal/PhysicalType/Bandwidth | R | HIGH (0056) / MED |
| 005A | refresh SSID list | SSIDListRefreshReply | cmd | HIGH |
| 0064 | **wireless security (infra)** | AuthenticationAlgorithm(B), SecurityMode(B), DefaultWEPKey(B) | R/**W** | HIGH |
| 0065 | admin password | PasswordLength, Password (CheckPassword) | R | MED |
| 0069 | **radio on/off** | EnableWirelessLAN(B) | R/**W** | HIGH |
| 006B | setup info | setup status | R | MED |
| 006C | **infra SetDetail (Wi-Fi join)** | SSID, STAMode, SecurityMode, SecurityPassword(1B-prefix) | R/**W** | HIGH |
| 0080 / 0081 | Windows Rally / WSD | rally status; WSDLocation, EnableWSDAttribute | R/W | MED |
| 0093 | **current STA status** | SSID, BSSID, Channel, STAMode, 802.11 mode, rates | R | HIGH [live] |
| 0094 | **stored STA list** | per-entry SSID, SetupMode.N.* (escaped-SSID bug read here) | R | HIGH [live] |
| 0096 | STA detail | signal / rate detail | R | MED |
| 0099 / 009A | **infra STA settings** | stored SSID, 802.11 mode (b/g/n); escaped-SSID bug first seen here | R | source conflict (see below) |
| 0100 | **lock / capability** | LockMode(B), LockTimeout, PasswordHash, LockStatus, CipherType, ENPCType, Support* | R/**W** | HIGH [live] |
| 0103 | **ECDH capability / Password namespace** | Password(VarByteArray 2B), ResponseKey, Support* (command fn unconfirmed) | R/**W** (infra) | HIGH namespace |
| 0104 | mode-3 AES envelope | encrypted wrapper (0052 / infra path only) | — | HIGH |
| 0110 | power state | CurrentPowerState(B), PowerMgmtCommandSupport, WakeupTime | R | HIGH |
| 0111 | **ExecutePowerMgmtCommand** | PowerMgmtCommand, PowerMgmtCommandReply (sleep/wake/reboot) | **W/cmd** | HIGH |

`00/0099` & `00/009A` **source conflict:** an early read returned the stored infra
SSID (and the escaped apostrophe was first observed here, plus `IEEE 802.11b/g/n`
on 0099 and `Auto` / `IEEE 802.11b` on 009A); a later `Q` sweep of the same
functions returned `0xffff`. The read likely needs a specific query type or
transaction context — resolve with a live read before relying on them. The same
stored target is also visible in `00/0094`.

**deviceTypes 01–05** (device-class sub-interfaces): `01/0001` print-server
info; `02/0000,0001` storage; `03/0000,0001` printer; `04/0000` POS printer;
`05/0000` scanner/scan-server info, `05/0011` scan storage (NotExtend),
`05/0013` scan storage (Extend). The ENCM gives little field detail for 01–05; a
live `Q` sweep is the way to map them for a scanner box.

**deviceType 07 — cableless (Simple-AP) setup:**

| fn | semantics | R/W | conf |
|---|---|---|---|
| 0000 | cableless capability / CablelessSetupType | R | HIGH |
| 0010 | **cableless Wi-Fi STA write** (STAMode/Channel/SSID/SecurityMode/SecurityPassword) | **W** | HIGH [live] |
| 0020 | cableless storage/shared enable (EnableShared, Reserved) | **W** | HIGH |
| 0030 | Simple-AP info (SSID/ClientCount/SecurityMode/SecurityPassword) | R/**W** | HIGH |
| 0037 | 50-byte opaque blob | R | [live] read; purpose unknown — an early ECDH-challenge guess, since a **red herring** (the handshake is `00/0103`) |
| 0100 | reserved (empty in ENCM) | — | — |

**Notes:**
- **Writable functions:** 00/0010 (IP), 00/0040_41 (naming), 00/0052 (SNMP,
  encrypted), 00/0064 (security), 00/0069 (radio), 00/006C (infra join), 00/0100
  (lock), 00/0103 (ECDH lock), 00/0111 (power), 07/0010 (cableless Wi-Fi), 07/0020
  (storage), 07/0030 (Simple-AP). Any persisted write almost certainly needs the
  `0x0100` lock transaction, like the Wi-Fi write.
- **Two Wi-Fi-join paths:** 00/006C (infra, needs the ECDH unlock on 0103) vs
  07/0010 (cableless, simple 0x0100 lock, live-proven). Use **07/0010** when
  provisioning from the DIRECT- AP.
- **Encryption:** only 00/0052 forces mode-3 (the 0104 wrapper); everything else
  is plaintext on this device.
- **Power/reboot lever:** 00/0111 ExecutePowerMgmtCommand (type C).
- **FactReset** — a factory-reset operation exists in the library (`CENECMNIFInfo`
  / ECSS `FactReset`); its function number is not pinned here. **Destructive: it
  clears all settings — gate it carefully and never issue it as part of
  provisioning.**
- **Other interfaces (out of scope, noted):** the scanner also exposes an
  **ECSS/SOAP** control surface (`application/soap+xml`, WS-Addressing,
  `CECSSHTTPEndPoint` over HTTP / `CECSSUSBEndPoint` over USB) that mirrors many
  of these operations, and **SNMP v1** (community `epson`, Epson subtree
  `1.3.6.1.4.1.1248` — firmware/serial only, no Wi-Fi settings). ENPC is the one
  we use; these are alternatives if ever needed.

### Field layouts for the high-value writable functions

**[static]** Payload after the leading `<MAC>`. Read current values first and
keep them to restore.

- **IP config — `00/0x0010` (`S`):**
  `EnableIP(1) | NICAutoIP(1) | IPAddress(4) | SubnetMask(4) | Gateway(4)`
  (IPV4Address fields explicit in the schema; NICAutoIP is the DHCP on/off flag).
- **Device/host name — `00/0x0040_41` (`S`):** `EnableMSNetwork(1)` then
  `DomainName` / `NodeName` / `GroupName` (String, zero-padded; sizes MED —
  commonly ≤15). NodeName is the host name on the network.
- **Infra Wi-Fi join — `00/0x006C` (`C`):** `SSID`, `STAMode`, `SecurityMode`,
  `SecurityPassword` (`VarByteArrayBytePrefix`, 1-byte prefix) — the non-cableless
  sibling of 07/0x0010.
- **Simple-AP (rename/secure DIRECT-) — `07/0x0030` (`S`):** SSID (ByteArray 32),
  SecurityMode (Byte), SecurityPassword (1-byte prefix).
- **Power command — `00/0x0111` (`C`):** PowerMgmtCommand (the sleep/wake/reboot
  selector); the one explicit device-command function.
- **SNMP/community — `00/0x0052` (`S/C`):** CommunityType(WEPKeyInfo),
  RCThreshold(UShort), FragmentThreshold(UShort), APDensity(Byte). **Encrypted
  (mode-3)** — this is the one place the ECDH/AES model actually applies.

## Platform hand-over (what each OS supplies automatically)

The protocol is platform-independent; what differs is how each platform hands the
current SSID and password to the provisioning code:

- **macOS** — SSID via CoreWLAN; password from the Keychain with the user's
  approval (`security find-generic-password -wa <SSID>`). Epson's installer does
  exactly this (`GetKeychainPasswordWithESSID:`). **[static]** for the installer;
  the `security` command is standard macOS.
- **iOS** — SSID via `NEHotspotNetwork` (needs the Access Wi-Fi Information
  entitlement and location permission); password never available, user types it
  once. iOS gives apps no USB access → **Wi-Fi Direct only**.
- **Android** — SSID from the Wi-Fi APIs; password never, user types it. Both
  transports apply.
- **Windows** — SSID and stored profiles available; both transports apply.

(The platform rows are from the issue's framing plus the installer's observed
behaviour, not separately exercised.)

## Recommended implementation

1. **Wi-Fi Direct path first** (new ticket, e.g. a `scan-cli wifi-setup`
   subcommand and the shared logic behind it). Small, no cryptography — the three
   plaintext ENPC packets over UDP 3289. Honour the rules above: retry to the
   result code, confirm the write before the lock, write the SSID as real UTF-8
   (never XML-escape the apostrophe), verify by the scanner joining the target,
   take the passphrase from a prompt and **never log it**.
   - The scanner is **2.4 GHz only**; an iPhone hotspot needs "Maximize
     Compatibility".
   - iOS Personal Hotspot isolates client-to-client traffic: a box and the
     scanner, both joined to the same phone hotspot as clients, cannot reach each
     other. The phone's own apps reach the scanner (host→client). A box+scanner
     deployment must not rely on both being hotspot clients.
2. **USB path** shares all the ENPC logic — wrap the same frames in END4 as above
   (init + dummy + END4, then read past `@BDC` to the END4 reply). Resolve the
   two live-verify points (DDS count, cmd=1) on the hardware; the device is flaky
   (auto-sleep, one-time packet-mode exit) so build in the re-sync flush.
3. **Infrastructure/Unlock103 only if ever needed** — it is the crypto path, and
   provisioning from the scanner's own DIRECT- AP never requires it.

Implement the ESC/I-2 and ENPC code ourselves from observed behaviour; Epson's
libraries are reference only, not a source to copy (`docs/review-rules.md` R9).

## Open / to verify live

- **USB:** exact `DDS` dummy count (read the device ID; fallback 512) and
  confirming `cmd=1` for a one-frame request; the reply parser and re-sync
  exercised end to end on the device. (Framing itself is settled.)
- SecurityMode values other than WPA2-PSK (`0x04`) and open (`0x00`) — read the
  scanner's own stored value for WEP or mixed targets.
- Functions marked MED in the map are detailed sparsely by the ENCM; confirm
  their fields with a live `Q` before any `S`.
- The Unlock103 request's exact function number and a verified admin password —
  only if infrastructure provisioning is ever built.
