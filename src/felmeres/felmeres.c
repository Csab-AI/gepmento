/* Második rajt – Gépfelmérés 0.9
 * Natív Win32 program, Windows XP SP2-től Windows 11-ig.
 * Csak olvas: a lemezeket 0 hozzáférési joggal nyitja meg.
 * Egyetlen módosító művelete a kérésre végzett betűjel-hozzárendelés
 * egy betűjel nélküli cserélhető kötethez (rendszergazdai jog kell hozzá).
 */
#define WIN32_LEAN_AND_MEAN
#define _WIN32_WINNT 0x0501
#include <windows.h>
#include <winioctl.h>
#include <commctrl.h>
#include <shellapi.h>

#define APP_TITLE L"Második rajt  |  Gépfelmérés 0.9"
#define WM_APP_LINE  (WM_APP + 1)
#define WM_APP_STEP  (WM_APP + 2)
#define WM_APP_DONE  (WM_APP + 3)

static HWND g_wnd, g_step, g_clock, g_bar, g_box, g_hint, g_btnGuide, g_btnLetter, g_btnClose;
static HFONT g_font, g_fontBig;
static DWORD g_start;
static WCHAR g_dir[MAX_PATH];
static WCHAR g_guide[MAX_PATH];
static WCHAR g_noLetterVol[64];   /* \\?\Volume{...}\ – betűjel nélküli cserélhető kötet */
static int g_noLetterUnreadable;  /* a kötet fájlrendszere ezen a Windowson nem olvasható */

/* felmérés eredménye */
static DWORD g_ramMiB;
static int g_lm, g_pae, g_sse2, g_cpuidOk;
static int g_osIs64;
static int g_firmware; /* 0 ismeretlen, 1 BIOS, 2 UEFI */
static int g_bad;

/* ---------- apró segédek (CRT nélkül) ---------- */
static void post_line(const WCHAR *s)
{
    int n = lstrlenW(s) + 1;
    WCHAR *p = (WCHAR *)HeapAlloc(GetProcessHeap(), 0, n * sizeof(WCHAR));
    if (!p) return;
    lstrcpyW(p, s);
    PostMessageW(g_wnd, WM_APP_LINE, 0, (LPARAM)p);
}

static void trim(WCHAR *s)
{
    int n = lstrlenW(s), i = 0, j;
    while (n > 0 && (s[n - 1] == L' ' || s[n - 1] == L'\t')) s[--n] = 0;
    while (s[i] == L' ' || s[i] == L'\t') i++;
    if (i) { for (j = 0; s[i + j]; j++) s[j] = s[i + j]; s[j] = 0; }
}

static int reg_str(HKEY root, const WCHAR *key, const WCHAR *name, WCHAR *out, DWORD cch)
{
    HKEY h; DWORD type = 0, cb = (cch - 1) * sizeof(WCHAR);
    out[0] = 0;
    if (RegOpenKeyExW(root, key, 0, KEY_READ, &h) != ERROR_SUCCESS) return 0;
    if (RegQueryValueExW(h, name, NULL, &type, (BYTE *)out, &cb) != ERROR_SUCCESS || type != REG_SZ) {
        RegCloseKey(h); out[0] = 0; return 0;
    }
    out[cb / sizeof(WCHAR)] = 0;
    RegCloseKey(h);
    trim(out);
    return out[0] != 0;
}

static void ansi_to_w(const char *a, WCHAR *w, int cch)
{
    int n = MultiByteToWideChar(CP_ACP, 0, a, -1, w, cch);
    if (n <= 0) w[0] = 0;
    trim(w);
}

/* GB egy tizedessel, 64 bites osztás nélkül a formázóban */
static void fmt_gb(ULONGLONG bytes, WCHAR *out)
{
    DWORD tenth = (DWORD)(bytes / 100000000ULL); /* 0,1 GB egységek */
    wsprintfW(out, L"%u,%u GB", tenth / 10, tenth % 10);
}

/* ---------- 1. lépés: gép és memória ---------- */
static void step_machine(void)
{
    WCHAR man[128], prod[128], line[400];
    MEMORYSTATUSEX ms;
    if (!reg_str(HKEY_LOCAL_MACHINE, L"HARDWARE\\DESCRIPTION\\System\\BIOS", L"SystemManufacturer", man, 128))
        lstrcpyW(man, L"");
    if (!reg_str(HKEY_LOCAL_MACHINE, L"HARDWARE\\DESCRIPTION\\System\\BIOS", L"SystemProductName", prod, 128))
        lstrcpyW(prod, L"");
    if (man[0] || prod[0]) wsprintfW(line, L"Gép    %s %s", man, prod);
    else lstrcpyW(line, L"Gép    típus ismeretlen (XP-n ez gyakori)");
    post_line(line);

    ms.dwLength = sizeof(ms);
    if (GlobalMemoryStatusEx(&ms)) {
        g_ramMiB = (DWORD)(ms.ullTotalPhys / 1048576ULL);
        wsprintfW(line, L"Memória (amit a Windows lát)    %u MiB", g_ramMiB);
    } else {
        g_ramMiB = 0; g_bad++;
        lstrcpyW(line, L"Memória    nem olvasható");
    }
    post_line(line);
    if (!g_osIs64 && g_ramMiB >= 3000 && g_ramMiB <= 3600)
        post_line(L"    32 bites Windows legfeljebb kb. 3,5 GB-ot lát; a gépben több is lehet.");
}

/* ---------- 2. lépés: processzor ---------- */
static void cpuid(unsigned leaf, unsigned *a, unsigned *b, unsigned *c, unsigned *d)
{
    __asm__ __volatile__("cpuid" : "=a"(*a), "=b"(*b), "=c"(*c), "=d"(*d) : "a"(leaf), "c"(0));
}

static int has_cpuid(void)
{
    unsigned long f1, f2;
    __asm__ __volatile__(
        "pushfl\n\tpopl %0\n\tmovl %0, %1\n\txorl $0x200000, %0\n\t"
        "pushl %0\n\tpopfl\n\tpushfl\n\tpopl %0\n\tpushl %1\n\tpopfl"
        : "=&r"(f1), "=&r"(f2));
    return ((f1 ^ f2) & 0x200000) != 0;
}

static void step_cpu(void)
{
    WCHAR name[128], line[300];
    unsigned a, b, c, d, maxext;
    if (!reg_str(HKEY_LOCAL_MACHINE, L"HARDWARE\\DESCRIPTION\\System\\CentralProcessor\\0",
                 L"ProcessorNameString", name, 128))
        lstrcpyW(name, L"ismeretlen");
    wsprintfW(line, L"Processzor    %s", name);
    post_line(line);

    g_cpuidOk = has_cpuid();
    if (g_cpuidOk) {
        cpuid(1, &a, &b, &c, &d);
        g_pae = (d >> 6) & 1;
        g_sse2 = (d >> 26) & 1;
        cpuid(0x80000000u, &maxext, &b, &c, &d);
        if (maxext >= 0x80000001u) {
            cpuid(0x80000001u, &a, &b, &c, &d);
            g_lm = (d >> 29) & 1;
        }
    }
    wsprintfW(line, L"64 bites processzor    %s", !g_cpuidOk ? L"nem ellenőrizhető" : g_lm ? L"igen" : L"nem");
    post_line(line);
    if (!g_lm) {
        wsprintfW(line, L"PAE / SSE2    %s / %s", g_pae ? L"van" : L"nincs", g_sse2 ? L"van" : L"nincs");
        post_line(line);
    }
    wsprintfW(line, L"Futó Windows    %s, %s indítás", g_osIs64 ? L"64 bites" : L"32 bites",
              g_firmware == 2 ? L"UEFI" : g_firmware == 1 ? L"BIOS" : L"ismeretlen");
    post_line(line);
}

/* ---------- 3. lépés: meghajtók ---------- */
static const WCHAR *bus_name(int t)
{
    switch (t) {
    case 1: return L"SCSI"; case 2: return L"ATAPI"; case 3: return L"ATA"; case 4: return L"1394";
    case 7: return L"USB"; case 8: return L"RAID"; case 10: return L"SAS"; case 11: return L"SATA";
    case 12: return L"SD"; case 13: return L"MMC"; case 17: return L"NVMe";
    default: return L"";
    }
}

static void step_disks(void)
{
    int i, found = 0;
    WCHAR path[64], line[400], model[160], size[32];
    post_line(L"Meghajtók (a pendrive is látszhat)");
    for (i = 0; i < 16; i++) {
        HANDLE h;
        BYTE buf[1024];
        DWORD got = 0;
        STORAGE_PROPERTY_QUERY q;
        int bus = 0, removable = 0;
        ULONGLONG bytes = 0;
        wsprintfW(path, L"\\\\.\\PhysicalDrive%d", i);
        h = CreateFileW(path, 0, FILE_SHARE_READ | FILE_SHARE_WRITE, NULL, OPEN_EXISTING, 0, NULL);
        if (h == INVALID_HANDLE_VALUE) continue;
        found++;
        model[0] = 0;
        ZeroMemory(&q, sizeof(q));
        q.PropertyId = StorageDeviceProperty;
        q.QueryType = PropertyStandardQuery;
        if (DeviceIoControl(h, IOCTL_STORAGE_QUERY_PROPERTY, &q, sizeof(q), buf, sizeof(buf), &got, NULL)
            && got >= sizeof(STORAGE_DEVICE_DESCRIPTOR)) {
            STORAGE_DEVICE_DESCRIPTOR *sd = (STORAGE_DEVICE_DESCRIPTOR *)buf;
            char tmp[200]; int n = 0;
            tmp[0] = 0;
            if (sd->VendorIdOffset && sd->VendorIdOffset < got) {
                lstrcpynA(tmp, (char *)buf + sd->VendorIdOffset, 60);
                n = lstrlenA(tmp);
                if (n) { tmp[n++] = ' '; tmp[n] = 0; }
            }
            if (sd->ProductIdOffset && sd->ProductIdOffset < got)
                lstrcpynA(tmp + n, (char *)buf + sd->ProductIdOffset, 120);
            ansi_to_w(tmp, model, 160);
            bus = sd->BusType;
            removable = sd->RemovableMedia;
        }
        {
            DISK_GEOMETRY_EX gx;
            DISK_GEOMETRY g;
            if (DeviceIoControl(h, IOCTL_DISK_GET_DRIVE_GEOMETRY_EX, NULL, 0, &gx, sizeof(gx), &got, NULL))
                bytes = (ULONGLONG)gx.DiskSize.QuadPart;
            else if (DeviceIoControl(h, IOCTL_DISK_GET_DRIVE_GEOMETRY, NULL, 0, &g, sizeof(g), &got, NULL))
                bytes = (ULONGLONG)g.Cylinders.QuadPart * g.TracksPerCylinder * g.SectorsPerTrack * g.BytesPerSector;
        }
        CloseHandle(h);
        if (bytes) fmt_gb(bytes, size); else lstrcpyW(size, L"méret ismeretlen");
        wsprintfW(line, L"    Lemez %d    %s  ·  %s%s%s", i, model[0] ? model : L"Ismeretlen típus", size,
                  bus_name(bus)[0] ? L"  ·  " : L"", bus_name(bus));
        if (removable || bus == 7) lstrcatW(line, L"  (külső / cserélhető)");
        post_line(line);
    }
    if (!found) { post_line(L"    Nem olvasható (régi Windowson rendszergazdai jog kellhet)."); g_bad++; }
}

/* ---------- pendrive: betűjel nélküli cserélhető kötet keresése ---------- */
typedef HANDLE(WINAPI *pFindFirstVolumeW)(LPWSTR, DWORD);
typedef BOOL(WINAPI *pFindNextVolumeW)(HANDLE, LPWSTR, DWORD);
typedef BOOL(WINAPI *pFindVolumeClose)(HANDLE);
typedef BOOL(WINAPI *pGetVolumePathNamesForVolumeNameW)(LPCWSTR, LPWSTR, DWORD, PDWORD);

static void step_usb_volumes(void)
{
    HMODULE k = GetModuleHandleW(L"kernel32.dll");
    pFindFirstVolumeW ffv = (pFindFirstVolumeW)GetProcAddress(k, "FindFirstVolumeW");
    pFindNextVolumeW fnv = (pFindNextVolumeW)GetProcAddress(k, "FindNextVolumeW");
    pFindVolumeClose fvc = (pFindVolumeClose)GetProcAddress(k, "FindVolumeClose");
    pGetVolumePathNamesForVolumeNameW gvp =
        (pGetVolumePathNamesForVolumeNameW)GetProcAddress(k, "GetVolumePathNamesForVolumeNameW");
    WCHAR vol[64], names[256], fs[32], line[300];
    HANDLE f;
    if (!ffv || !fnv || !fvc || !gvp) return;
    f = ffv(vol, 64);
    if (f == INVALID_HANDLE_VALUE) return;
    do {
        DWORD len = 0;
        UINT type = GetDriveTypeW(vol);
        if (type != DRIVE_REMOVABLE) continue;
        names[0] = 0;
        if (!gvp(vol, names, 256, &len)) continue;
        if (names[0]) {
            /* van betűjele: olvasható-e a fájlrendszer? */
            if (!GetVolumeInformationW(names, NULL, 0, NULL, NULL, NULL, fs, 32)) {
                wsprintfW(line, L"Cserélhető meghajtó %s: a fájlrendszere ezen a Windowson nem olvasható.", names);
                post_line(line);
                g_noLetterUnreadable = 1;
            }
            continue;
        }
        /* nincs betűjele */
        lstrcpyW(g_noLetterVol, vol);
        if (!GetVolumeInformationW(vol, NULL, 0, NULL, NULL, NULL, fs, 32)) g_noLetterUnreadable = 1;
    } while (fnv(f, vol, 64));
    fvc(f);
    if (g_noLetterVol[0]) {
        post_line(L"Van betűjel nélküli cserélhető kötet. A „Pendrive megnyitása” gomb betűjelet ad neki.");
    }
}

/* ---------- Broadcom Wi-Fi ---------- */
/* PCI-azonosítók (14E4:xxxx), amelyekhez a Mint a "wl" (broadcom-sta) meghajtót használja; a Második rajt telepítő
   ezt a Mint saját csomagtárából, internet nélkül felteszi. A Windows eszköz-nyilvántartásából olvassuk. */
static int hex4(const WCHAR *s)
{
    int v = 0, i;
    for (i = 0; i < 4; i++) {
        WCHAR c = s[i];
        v <<= 4;
        if (c >= L'0' && c <= L'9') v |= c - L'0';
        else if (c >= L'a' && c <= L'f') v |= c - L'a' + 10;
        else if (c >= L'A' && c <= L'F') v |= c - L'A' + 10;
        else return -1;
    }
    return v;
}

static int has_broadcom_wifi(void)
{
    static const WCHAR pre[] = L"VEN_14E4&DEV_";
    static const unsigned short ids[] = {0x4311, 0x4312, 0x4313, 0x4315, 0x4328, 0x4329, 0x432a, 0x432b, 0x432c,
                                         0x432d, 0x4331, 0x4353, 0x4357, 0x4358, 0x4359, 0x4365, 0x43a0, 0x43b1};
    HKEY h;
    WCHAR nm[200];
    DWORD i, n;
    int found = 0, k, j, id;
    if (RegOpenKeyExW(HKEY_LOCAL_MACHINE, L"SYSTEM\\CurrentControlSet\\Enum\\PCI", 0, KEY_READ, &h) != ERROR_SUCCESS)
        return 0;
    for (i = 0; !found; i++) {
        n = 200;
        if (RegEnumKeyExW(h, i, nm, &n, NULL, NULL, NULL, NULL) != ERROR_SUCCESS) break;
        if (n < 17) continue;
        for (k = 0; pre[k]; k++)
            if ((nm[k] | 0x20) != (pre[k] | 0x20)) break;
        if (pre[k]) continue;
        id = hex4(nm + 13);
        for (j = 0; j < (int)(sizeof(ids) / sizeof(ids[0])); j++)
            if (id == ids[j]) found = 1;
    }
    RegCloseKey(h);
    return found;
}

static void step_wifi(void)
{
    if (!has_broadcom_wifi()) return;
    post_line(L"Wi-Fi    Broadcom Wi-Fi-kártya van a gépben.");
    post_line(L"    A Linux Mint telepítő a meghajtóját magától feltelepíti, internet nélkül is.");
    post_line(L"    Az antiX-hez és bármilyen későbbi javításhoz kábeles internet kell az első beállításnál.");
}

/* ---------- ajánlás ---------- */
static const WCHAR *recommendation(void)
{
    if (g_cpuidOk && !g_lm) {
        if (!g_pae)
            return L"32 bites, régi processzor. A Mint nem fut rajta. A pendrive menüjében az antiX 32 bites "
                   L"sort indítsd: az automatikusan telepít is.";
        return L"32 bites processzor. A Mint nem fut rajta, de az antiX 32 bites igen. "
               L"A pendrive menüjében azt indítsd: az automatikusan telepít is.";
    }
    if (!g_cpuidOk)
        return L"A processzort nem sikerült ellenőrizni. Indítsd a gépet a pendrive-ról: ott a telepítő újra megnézi.";
    if (g_ramMiB == 0)
        return L"A memória ismeretlen. Indítsd a gépet a pendrive-ról, és az Xfce kiadással kezdj.";
    if (g_ramMiB < 1700)
        return L"64 bites, de kevés a memória. A pendrive antiX 32 bites rendszere fut rajta jól; a Mint Xfce lassú lehet.";
    if (g_ramMiB < 2900)
        return L"Linux Mint Xfce. 2 GB memóriával használható, de a böngésző lassú lehet.";
    if (g_ramMiB < 7400)
        return L"Linux Mint Xfce ajánlott. A MATE is kipróbálható.";
    return L"Erős gép: a Cinnamon is jó választás. Az Xfce és a MATE is kipróbálható.";
}

/* ---------- munkaszál ---------- */
static DWORD WINAPI worker(LPVOID p)
{
    (void)p;
    PostMessageW(g_wnd, WM_APP_STEP, 1, 0);
    step_machine();
    PostMessageW(g_wnd, WM_APP_STEP, 2, 0);
    step_cpu();
    PostMessageW(g_wnd, WM_APP_STEP, 3, 0);
    step_disks();
    step_usb_volumes();
    step_wifi();
    PostMessageW(g_wnd, WM_APP_DONE, 0, 0);
    return 0;
}

/* ---------- környezet ---------- */
typedef void(WINAPI *pGetNativeSystemInfo)(LPSYSTEM_INFO);
typedef BOOL(WINAPI *pGetFirmwareType)(int *);
typedef DWORD(WINAPI *pGetFirmwareEnvironmentVariableW)(LPCWSTR, LPCWSTR, PVOID, DWORD);

static void detect_env(void)
{
    HMODULE k = GetModuleHandleW(L"kernel32.dll");
    pGetNativeSystemInfo gnsi = (pGetNativeSystemInfo)GetProcAddress(k, "GetNativeSystemInfo");
    pGetFirmwareType gft = (pGetFirmwareType)GetProcAddress(k, "GetFirmwareType");
    pGetFirmwareEnvironmentVariableW gfev =
        (pGetFirmwareEnvironmentVariableW)GetProcAddress(k, "GetFirmwareEnvironmentVariableW");
    SYSTEM_INFO si;
    OSVERSIONINFOW ov;
    ZeroMemory(&si, sizeof(si));
    if (gnsi) { gnsi(&si); g_osIs64 = si.wProcessorArchitecture == PROCESSOR_ARCHITECTURE_AMD64; }
    ov.dwOSVersionInfoSize = sizeof(ov);
    GetVersionExW(&ov);
    if (gft) {
        int t = 0;
        if (gft(&t)) g_firmware = (t == 2) ? 2 : (t == 1) ? 1 : 0;
    } else if (ov.dwMajorVersion < 6) {
        g_firmware = 1; /* XP: mindig BIOS */
    } else if (gfev) {
        DWORD r = gfev(L"", L"{00000000-0000-0000-0000-000000000000}", NULL, 0);
        if (r == 0) g_firmware = (GetLastError() == ERROR_INVALID_FUNCTION) ? 1 : 2;
    }
}

/* ---------- betűjel adása ---------- */
static void assign_letter(void)
{
    DWORD mask = GetLogicalDrives();
    WCHAR root[4] = L"X:\\", msg[300];
    int l;
    for (l = 'Z'; l >= 'D'; l--) if (!(mask & (1u << (l - 'A')))) break;
    if (l < 'D') { MessageBoxW(g_wnd, L"Nincs szabad betűjel.", L"Második rajt", MB_ICONWARNING); return; }
    root[0] = (WCHAR)l;
    if (!SetVolumeMountPointW(root, g_noLetterVol)) {
        wsprintfW(msg, L"A betűjelet nem sikerült hozzárendelni (hibakód %u).\r\n"
                       L"Jobb kattintás a programon, majd Futtatás rendszergazdaként.", GetLastError());
        MessageBoxW(g_wnd, msg, L"Második rajt", MB_ICONWARNING);
        return;
    }
    if (g_noLetterUnreadable) {
        wsprintfW(msg, L"A pendrive a(z) %c: betűjelet kapta, de a fájlrendszerét ez a Windows nem tudja olvasni "
                       L"(XP-n az exFAT ilyen).\r\n\r\nNem gond: a gépet közvetlenül a pendrive-ról is indíthatod "
                       L"(indítómenü: F12, F9 vagy Esc).", l);
        MessageBoxW(g_wnd, msg, L"Második rajt", MB_ICONINFORMATION);
    } else {
        ShellExecuteW(g_wnd, L"open", root, NULL, NULL, SW_SHOWNORMAL);
    }
    ShowWindow(g_btnLetter, SW_HIDE);
}

/* ---------- ablak ---------- */
static HWND mk(const WCHAR *cls, const WCHAR *txt, DWORD style, int x, int y, int w, int h, int id)
{
    HWND c = CreateWindowExW(0, cls, txt, WS_CHILD | WS_VISIBLE | style, x, y, w, h, g_wnd,
                             (HMENU)(INT_PTR)id, GetModuleHandleW(NULL), NULL);
    SendMessageW(c, WM_SETFONT, (WPARAM)g_font, TRUE);
    return c;
}

static void on_done(void)
{
    WCHAR t[600];
    KillTimer(g_wnd, 1);
    SendMessageW(g_bar, PBM_SETPOS, 3, 0);
    SetWindowTextW(g_step, g_bad ? L"3 / 3    A felmérés hiányos" : L"3 / 3    A felmérés elkészült");
    wsprintfW(t, L"%s\r\n\r\nTelepíteni a gépet a pendrive-ról indítva lehet. Ott a telepítő újra felméri a gépet.",
              recommendation());
    SetWindowTextW(g_hint, t);
    SendMessageW(g_box, EM_SETSEL, (WPARAM)-1, (LPARAM)-1);
    SendMessageW(g_box, EM_REPLACESEL, FALSE, (LPARAM)L"\r\nJavaslat: ");
    SendMessageW(g_box, EM_REPLACESEL, FALSE, (LPARAM)recommendation());
    SetWindowTextW(g_btnClose, L"Bezárás");
    if (g_noLetterVol[0]) ShowWindow(g_btnLetter, SW_SHOW);
}

static LRESULT CALLBACK wndproc(HWND h, UINT m, WPARAM w, LPARAM l)
{
    switch (m) {
    case WM_CTLCOLORSTATIC: {
        HDC dc = (HDC)w;
        SetBkMode(dc, TRANSPARENT);
        SetTextColor(dc, RGB(20, 54, 60));
        if ((HWND)l == g_box) { SetBkColor(dc, RGB(255, 255, 255)); return (LRESULT)GetStockObject(WHITE_BRUSH); }
        return (LRESULT)GetClassLongPtrW(h, GCLP_HBRBACKGROUND);
    }
    case WM_TIMER: {
        WCHAR t[32];
        wsprintfW(t, L"%u mp", (GetTickCount() - g_start) / 1000);
        SetWindowTextW(g_clock, t);
        return 0;
    }
    case WM_APP_STEP: {
        static const WCHAR *names[] = {L"", L"1 / 3    A gép és a memória", L"2 / 3    A processzor",
                                       L"3 / 3    A meghajtók"};
        SetWindowTextW(g_step, names[w]);
        SendMessageW(g_bar, PBM_SETPOS, w - 1, 0);
        return 0;
    }
    case WM_APP_LINE: {
        WCHAR *p = (WCHAR *)l;
        SendMessageW(g_box, EM_SETSEL, (WPARAM)-1, (LPARAM)-1);
        SendMessageW(g_box, EM_REPLACESEL, FALSE, (LPARAM)p);
        SendMessageW(g_box, EM_REPLACESEL, FALSE, (LPARAM)L"\r\n");
        HeapFree(GetProcessHeap(), 0, p);
        return 0;
    }
    case WM_APP_DONE: on_done(); return 0;
    case WM_COMMAND:
        if (LOWORD(w) == 10) {
            if ((INT_PTR)ShellExecuteW(h, L"open", g_guide, NULL, NULL, SW_SHOWNORMAL) <= 32)
                MessageBoxW(h, L"Nyisd meg a pendrive-on a START.html fájlt.", L"Második rajt", MB_ICONINFORMATION);
        } else if (LOWORD(w) == 11) {
            assign_letter();
        } else if (LOWORD(w) == 12) {
            DestroyWindow(h);
        }
        return 0;
    case WM_DESTROY: PostQuitMessage(0); return 0;
    }
    return DefWindowProcW(h, m, w, l);
}

void WINAPI start(void)
{
    INITCOMMONCONTROLSEX ic;
    WNDCLASSW wc;
    MSG msg;
    RECT r = {0, 0, 640, 520};
    OSVERSIONINFOW ov;
    const WCHAR *face;
    WCHAR *slash;
    DWORD tid;

    ic.dwSize = sizeof(ic);
    ic.dwICC = ICC_PROGRESS_CLASS | ICC_STANDARD_CLASSES;
    InitCommonControlsEx(&ic);
    detect_env();

    GetModuleFileNameW(NULL, g_dir, MAX_PATH);
    slash = g_dir + lstrlenW(g_dir);
    while (slash > g_dir && *slash != L'\\') slash--;
    *slash = 0;
    lstrcpyW(g_guide, g_dir);
    lstrcatW(g_guide, L"\\START.html");

    ov.dwOSVersionInfoSize = sizeof(ov);
    GetVersionExW(&ov);
    face = ov.dwMajorVersion >= 6 ? L"Segoe UI" : L"Tahoma";
    g_font = CreateFontW(-15, 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, face);
    g_fontBig = CreateFontW(-23, 0, 0, 0, FW_BOLD, 0, 0, 0, DEFAULT_CHARSET, 0, 0, CLEARTYPE_QUALITY, 0, face);

    ZeroMemory(&wc, sizeof(wc));
    wc.lpfnWndProc = wndproc;
    wc.hInstance = GetModuleHandleW(NULL);
    wc.hCursor = LoadCursorW(NULL, (LPCWSTR)IDC_ARROW);
    wc.hIcon = LoadIconW(wc.hInstance, MAKEINTRESOURCEW(1));
    wc.hbrBackground = CreateSolidBrush(RGB(239, 244, 240));
    wc.lpszClassName = L"Rajt09";
    RegisterClassW(&wc);
    AdjustWindowRect(&r, WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_MINIMIZEBOX, FALSE);
    g_wnd = CreateWindowExW(0, L"Rajt09", APP_TITLE, WS_OVERLAPPED | WS_CAPTION | WS_SYSMENU | WS_MINIMIZEBOX,
                            CW_USEDEFAULT, CW_USEDEFAULT, r.right - r.left, r.bottom - r.top, NULL, NULL,
                            wc.hInstance, NULL);
    {
        HWND t = mk(L"STATIC", L"A számítógép felmérése", 0, 24, 16, 590, 34, 0);
        SendMessageW(t, WM_SETFONT, (WPARAM)g_fontBig, TRUE);
    }
    g_step = mk(L"STATIC", L"Előkészítés…", 0, 24, 60, 480, 24, 0);
    g_clock = mk(L"STATIC", L"0 mp", SS_RIGHT, 510, 60, 106, 24, 0);
    g_bar = mk(PROGRESS_CLASSW, L"", 0, 24, 88, 592, 14, 0);
    SendMessageW(g_bar, PBM_SETRANGE, 0, MAKELPARAM(0, 3));
    g_box = mk(L"EDIT", L"", WS_BORDER | WS_VSCROLL | ES_MULTILINE | ES_READONLY | ES_AUTOVSCROLL, 24, 114, 592, 230, 0);
    g_hint = mk(L"STATIC", L"A felmérés csak adatokat olvas. A meghajtók között a pendrive is szerepelhet.", 0,
                24, 354, 592, 96, 0);
    g_btnGuide = mk(L"BUTTON", L"Útmutató megnyitása", BS_PUSHBUTTON, 24, 460, 200, 40, 10);
    g_btnLetter = mk(L"BUTTON", L"Pendrive megnyitása", BS_PUSHBUTTON, 236, 460, 190, 40, 11);
    g_btnClose = mk(L"BUTTON", L"Megszakítás", BS_PUSHBUTTON, 438, 460, 178, 40, 12);
    ShowWindow(g_btnLetter, SW_HIDE);
    if (GetFileAttributesW(g_guide) == INVALID_FILE_ATTRIBUTES) EnableWindow(g_btnGuide, FALSE);

    ShowWindow(g_wnd, SW_SHOW);
    UpdateWindow(g_wnd);
    g_start = GetTickCount();
    SetTimer(g_wnd, 1, 250, NULL);
    CloseHandle(CreateThread(NULL, 0, worker, NULL, 0, &tid));

    while (GetMessageW(&msg, NULL, 0, 0) > 0) {
        if (!IsDialogMessageW(g_wnd, &msg)) { TranslateMessage(&msg); DispatchMessageW(&msg); }
    }
    ExitProcess(0);
}
