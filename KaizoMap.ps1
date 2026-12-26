# Mappa degli indirizzi della ROM di Poly per il bridge.
# Poly ricompila la ROM ogni settimana e routine, tabelle e variabili si spostano.
# Qui le si ritrova confrontando il codice "normalizzato" (puntatori e chiamate BL azzerati,
# perché sono proprio loro a cambiare) con impronte prese da una ROM di riferimento.
# Le impronte sono hash: nel repository non finisce nessun byte della ROM di Poly.

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;

public static class KaizoMapEngine {
    public const int CodeEnd = 0x500000;
    public const int Win = 32;      // byte di ogni impronta

    static uint U32(byte[] r, int o) { return (uint)(r[o] | (r[o + 1] << 8) | (r[o + 2] << 16) | (r[o + 3] << 24)); }
    static int U16(byte[] r, int o) { return r[o] | (r[o + 1] << 8); }
    static bool LooksLikePointer(uint w) { uint t = w >> 24; return t == 2 || t == 3 || t == 8 || t == 9; }

    // Copia del codice senza ciò che cambia a ogni compilazione: puntatori, chiamate BL,
    // distanze dei LDR dal letterale e dei salti.
    public static byte[] Normalize(byte[] rom) {
        int end = Math.Min(CodeEnd, rom.Length);
        byte[] n = new byte[end];
        Array.Copy(rom, n, end);
        for (int i = 0; i + 3 < end; i += 2) {
            bool zero = (i % 4 == 0) && LooksLikePointer(U32(rom, i));
            if (!zero) zero = (U16(rom, i) & 0xF800) == 0xF000 && (U16(rom, i + 2) & 0xF800) == 0xF800;
            if (zero) { n[i] = 0; n[i + 1] = 0; n[i + 2] = 0; n[i + 3] = 0; i += 2; continue; }
            int h = U16(rom, i);
            if ((h & 0xF800) == 0x4800 || ((h & 0xF000) == 0xD000 && (h & 0x0F00) < 0x0E00)) n[i] = 0;
            else if ((h & 0xF800) == 0xE000) { n[i] = 0; n[i + 1] = 0xE0; }
        }
        return n;
    }

    public static ulong Hash(byte[] n, int off) {
        ulong h = 14695981039346656037UL;
        for (int i = off; i < off + Win; i++) { h ^= n[i]; h *= 1099511628211UL; }
        return h;
    }

    // Dove compare ogni impronta cercata: posizione, oppure -1 se compare più di una volta.
    public static Dictionary<ulong, int> Find(byte[] n, ulong[] wanted) {
        var want = new HashSet<ulong>(wanted);
        var found = new Dictionary<ulong, int>();
        for (int i = 0; i + Win <= n.Length; i += 2) {
            ulong h = Hash(n, i);
            if (!want.Contains(h)) continue;
            int seen;
            found[h] = found.TryGetValue(h, out seen) ? -1 : i;
        }
        return found;
    }

    // Impronte dei punti in cui il codice carica il letterale: per ogni LDR che lo legge, 32 byte
    // prima, attorno e dopo l'istruzione ("hash:posizione del LDR"), così basta che resti uguale un lato.
    public static string[] LiteralWindows(byte[] rom, byte[] n, uint value) {
        var list = new List<string>();
        for (int p = 0; p + 3 < n.Length; p += 4) {
            if (U32(rom, p) != value) continue;
            for (int i = p - 2; i >= Math.Max(0, p - 1022); i -= 2) {
                int h = U16(rom, i);
                if ((h & 0xF800) != 0x4800 || ((i + 4) & ~3) + (h & 0xFF) * 4 != p) continue;
                foreach (int at in new int[] { 0, 14, 28 })
                    if (i - at >= 0 && i - at + Win <= n.Length) list.Add(Hash(n, i - at).ToString("x16") + ":" + at);
            }
        }
        return list.ToArray();
    }

    // Il valore letto dal LDR che si trova "at" byte dopo "pos", oppure -1.
    public static long LiteralAt(byte[] rom, int pos, int at) {
        int i = pos + at, h = U16(rom, i);
        if ((h & 0xF800) != 0x4800) return -1;
        int p = ((i + 4) & ~3) + (h & 0xFF) * 4;
        return p + 3 < rom.Length ? (long)U32(rom, p) : -1;
    }

    public static int CountLiteral(byte[] rom, uint value) {
        int c = 0, end = Math.Min(CodeEnd, rom.Length);
        for (int i = 0; i + 3 < end; i += 4) if (U32(rom, i) == value) c++;
        return c;
    }

    // Record di 8 byte consecutivi i cui primi due byte sono i layout dati: la tabella dei livelli dello scouting.
    public static int[] FindLayoutRecords(byte[] rom, int[] layouts) {
        var list = new List<int>();
        for (int o = 0; o + 8 * layouts.Length <= rom.Length; o += 4) {
            bool ok = true;
            for (int k = 0; k < layouts.Length && ok; k++) ok = U16(rom, o + 8 * k) == layouts[k];
            if (ok) list.Add(o);
        }
        return list.ToArray();
    }

    // Oggetto di una mappa (24 byte): id locale, 0xC0, coordinate, otto zeri e uno script che inizia con "prefix".
    public static int[] FindObjectEvents(byte[] rom, int localId, int x, int y, byte[] prefix) {
        var list = new List<int>();
        for (int o = 0; o + 24 <= rom.Length; o += 4) {
            if (rom[o] != localId || rom[o + 1] != 0xC0 || (short)U16(rom, o + 4) != x || (short)U16(rom, o + 6) != y) continue;
            bool zeros = true;
            for (int i = 8; i < 16 && zeros; i++) zeros = rom[o + i] == 0;
            uint sp = U32(rom, o + 16);
            if (!zeros || (sp >> 24) != 8) continue;
            int s = (int)(sp & 0x1FFFFFF);
            if (s + prefix.Length > rom.Length) continue;
            bool same = true;
            for (int i = 0; i < prefix.Length && same; i++) same = rom[s + i] == prefix[i];
            if (same) list.Add(o);
        }
        return list.ToArray();
    }

    // Inizio della schermata "Save failed": LDR r3,=segnale; LDR r0,[r3]; CMP r0,#0; BEQ; MOVS r2,#0x80; LDR r0; LDR r1,
    // con lo stesso segnale che una funzione a parte azzera (MOVS r2,#0; LDR r3,=segnale; STR r2,[r3]; BX LR).
    // Restituisce dove sta il LDR r0,[r3].
    public static int[] FindSaveFailedCheck(byte[] rom) {
        int end = Math.Min(CodeEnd, rom.Length);
        var cleared = new HashSet<long>();
        for (int i = 0; i + 8 <= end; i += 2)
            if (U16(rom, i) == 0x2200 && (U16(rom, i + 2) & 0xFF00) == 0x4B00 && U16(rom, i + 4) == 0x601A && U16(rom, i + 6) == 0x4770)
                cleared.Add(LiteralAt(rom, i, 2));
        var list = new List<int>();
        for (int i = 0; i + 14 <= end; i += 2) {
            if ((U16(rom, i) & 0xFF00) != 0x4B00 || U16(rom, i + 2) != 0x6818 || U16(rom, i + 4) != 0x2800 || (U16(rom, i + 6) & 0xFF00) != 0xD000
                || U16(rom, i + 8) != 0x2280 || (U16(rom, i + 10) & 0xFF00) != 0x4800 || (U16(rom, i + 12) & 0xFF00) != 0x4900) continue;
            if (cleared.Contains(LiteralAt(rom, i, 0))) list.Add(i + 2);
        }
        return list.ToArray();
    }

    // All'inizio di una run il gioco accende il tutorial, VarSet(0x409D, 1), tranne quando il sito ha lasciato «2» (spento) nella sua casella:
    // CMP r3,#2; BEQ spento; MOVS r1,#1; LDR r0,=0x409D. Qui parte spento, tranne quando nella casella c'è «1» (acceso).
    // Come FixScriptGetter, restituisce quanti ne ha trovati e corregge se è uno solo.
    public static int FixTutorialDefault(byte[] rom) {
        int end = Math.Min(CodeEnd, rom.Length), count = 0, test = 0, off = 0;
        for (int i = 0; i + 8 <= end; i += 2) {
            if (U16(rom, i) != 0x2B02 || (U16(rom, i + 2) & 0xFF00) != 0xD000 || U16(rom, i + 4) != 0x2101 || LiteralAt(rom, i, 6) != 0x409D) continue;
            int o = i + 6 + 2 * (sbyte)rom[i + 2];
            if (o >= 0 && o + 4 <= end && U16(rom, o) == 0x2100 && LiteralAt(rom, o, 2) == 0x409D) { count++; test = i; off = o; }
        }
        if (count == 1) { rom[test] = 1; rom[test + 4] = 0; rom[off] = 1; }
        return count;
    }

    // Zona Safari (luogo 0x88), mappe all'aperto (tipo 3, «strada»): nell'intestazione il bit 3 di +0x19 dice se da lì si può volare (mappa della
    // città, tasto R). Poly l'ha tolto a tre e lasciato alla prima. Restituisce quante mappe ha trovato e lo toglie se sono quattro.
    public static int BlockSafariFly(byte[] rom) {
        var maps = new List<int>();
        for (int o = 0; o + 0x1C <= rom.Length; o += 4)
            if (U16(rom, o + 0x14) == 0x88 && rom[o + 0x17] == 3 && U16(rom, o + 0x1A) == 0
                && InRom(rom, U32(rom, o)) && InRom(rom, U32(rom, o + 4)) && InRom(rom, U32(rom, o + 8))) maps.Add(o);
        if (maps.Count == 4) foreach (int o in maps) rom[o + 0x19] &= 0xF7;
        return maps.Count;
    }

    // Routine che dà lo script di un personaggio della mappa: ne cerca la scheda nell'elenco della mappa (BL) e legge lo script da lì
    // (LDR r0,[r0,#0x10]) senza guardare se l'ha trovata. I Pokémon selvatici che camminano sulla mappa non sono nell'elenco:
    // premendo A davanti a loro parte uno script inesistente, che a volte manda il gioco in crash.
    // Poly la compila in due modi (3/11 e 5/12, poi 15/12): cambia solo l'inizio, che moltiplica per 36 il numero del personaggio.
    static readonly int[][] ScriptGetter = {
        new[] { 0x0600, 0x0E02, 0x0D40, 0x4B08, 0x1880, 0x0080, 0x181B, 0x7A18, 0xB500, 0x28FE, 0xD006, 0x7A9A, 0x7A59, -1, -1, 0x6900, 0xBC02, 0x4708, 0x4801, 0xE7FB },
        new[] { 0x00C2, 0x1812, 0x4B07, 0x0092, 0x189B, 0x7A18, 0xB500, 0x28FE, 0xD006, 0x7A9A, 0x7A59, -1, -1, 0x6900, 0xBC02, 0x4708, 0x4801, 0xE7FB } };
    // La stessa routine con una moltiplicazione più corta (MOVS r2,#36; MULS r2,r0): nel posto liberato entra CMP r0,#0; BEQ,
    // e senza scheda il risultato è 0, cioè nessuno script. Le prime due istruzioni servono solo alla prima forma. POP {pc} basta: la chiamano solo routine Thumb.
    static readonly int[] ScriptGetterFixed = { 0x0600, 0x0E00, 0x2224, 0x4342, 0x4B07, 0x189B, 0x7A18, 0xB500, 0x28FE, 0xD007, 0x7A9A, 0x7A59, -1, -1, 0x2800, 0xD000, 0x6900, 0xBD00, 0x4801, 0xE7FC };

    // Corregge la routine al suo posto, se è una sola. Restituisce quante ne ha trovate.
    public static int FixScriptGetter(byte[] rom) {
        int romEnd = Math.Min(CodeEnd, rom.Length), count = 0, size = 0, end = 0;
        foreach (int[] code in ScriptGetter)
            for (int i = 0; i + 2 * code.Length <= romEnd; i += 4) {
                int k = 0;
                while (k < code.Length && (code[k] < 0 || U16(rom, i + 2 * k) == code[k])) k++;
                if (k == code.Length) { count++; size = k; end = i + 2 * k; }
            }
        if (count != 1) return count;
        // La BL finisce due byte più indietro: la distanza da saltare aumenta di uno (si conta in mezze parole).
        int call = ((U16(rom, end - 14) & 0x7FF) << 11 | (U16(rom, end - 12) & 0x7FF)) + 1;
        for (int k = 1; k <= size; k++) {
            int h = ScriptGetterFixed[ScriptGetterFixed.Length - k];
            if (h < 0) h = k == 7 ? 0xF800 | (call & 0x7FF) : 0xF000 | (call >> 11 & 0x7FF);
            rom[end - 2 * k] = (byte)h; rom[end - 2 * k + 1] = (byte)(h >> 8);
        }
        return count;
    }

    // Casella con cui il sito manda i comandi alla ROM (per esempio "CMD_HATCH_EGG;<tipo>$"): il codice che la legge
    // cita il suo indirizzo e subito dopo il magic 0xCD1234AB. Restituisce l'indirizzo, o -1 se manca o non è unico.
    public static long FindHostMailbox(byte[] rom) {
        string text = System.Text.Encoding.ASCII.GetString(rom);
        if (text.IndexOf("CMD_HATCH_EGG\0", StringComparison.Ordinal) < 0 || text.IndexOf("CMD_OPEN_MENU_EGG\0", StringComparison.Ordinal) < 0) return -1;
        long found = -1;
        for (int i = 4; i + 4 <= rom.Length; i += 4) {
            if (BitConverter.ToUInt32(rom, i) != 0xCD1234AB) continue;
            long box = BitConverter.ToUInt32(rom, i - 4);
            if (box < 0x02000000 || box > 0x0203FFC0) continue;
            if (found >= 0 && found != box) return -1;
            found = box;
        }
        return found;
    }

    // Caso MON_DATA_IS_SHINY di GetBoxMonData: shiny = (metà di otId e personalità in XOR < 8) XOR bit 6 del byte +0x1F
    // (shinyModifier). LDR r1,[r0,#4]; LDR r3,[r0]; LSLS r2,r1,#16; EORS r2,r1; EORS r2,r3; LSLS r3,r3,#16; EORS r3,r2;
    // MOVS r1,#7; MOVS r2,#0; LSRS r3,r3,#16; CMP r1,r3; ADCS r2,r2; LDRB r3,[r0,#0x1F]; LSLS r3,r3,#25 sono uguali in
    // tutte le settimane; poi LSRS Rd,r3,#31 e EORS Rd,r2, ma Rd cambia (r4 il 3/11 e il 5/12, r3 il 15/12).
    // Restituisce l'indirizzo, o -1 se manca o non è unico.
    static readonly int[] ShinyCode = { 0x6841, 0x6803, 0x040A, 0x404A, 0x405A, 0x041B, 0x4053, 0x2107, 0x2200, 0x0C1B, 0x4299, 0x4152, 0x7FC3, 0x065B };
    public static long FindShinyGetter(byte[] rom) {
        int end = Math.Min(CodeEnd, rom.Length);
        long found = -1;
        for (int i = 0; i + 32 <= end; i += 2) {
            int k = 0;
            while (k < ShinyCode.Length && U16(rom, i + 2 * k) == ShinyCode[k]) k++;
            if (k < ShinyCode.Length) continue;
            int lsrs = U16(rom, i + 28), eors = U16(rom, i + 30);
            if ((lsrs & 0xFFF8) != 0x0FD8 || eors != (0x4050 | (lsrs & 7))) continue;
            if (found >= 0) return -1;
            found = 0x08000000L + i;
        }
        return found;
    }

    static bool InRom(byte[] rom, uint p) { return p >= 0x08000000 && p < 0x08000000 + rom.Length - 32; }
    static int Offset(byte[] rom, int o) { return (int)(U32(rom, o) - 0x08000000); }

    // Negozi speciali di Poly: negli script dei personaggi il comando 0xD9 seguito dal puntatore all'elenco degli strumenti (u16, chiuso da 0).
    // Da mapGroups (gruppi di mappe, uno dopo l'altro e chiusi dalla tabella stessa) si arriva alle mappe, che hanno i personaggi a +4 e il luogo a +0x14.
    // Restituisce { luogo, strumento, strumento, ... } per ogni negozio. Chi sta fuori dalla mappa (coordinate negative) non si raggiunge: non conta.
    public static int[][] FindShops(byte[] rom, int mapGroups) {
        var people = new List<int[]>();
        for (int g = mapGroups; InRom(rom, U32(rom, g)); g += 4) {
            int end = InRom(rom, U32(rom, g + 4)) ? Offset(rom, g + 4) : mapGroups;
            for (int m = Offset(rom, g); m < end && InRom(rom, U32(rom, m)); m += 4) {
                int map = Offset(rom, m);
                if (!InRom(rom, U32(rom, map + 4))) continue;
                int events = Offset(rom, map + 4);
                if (!InRom(rom, U32(rom, events + 4))) continue;
                for (int i = 0, o = Offset(rom, events + 4); i < rom[events] && o + 24 <= rom.Length; i++, o += 24) {
                    bool visible = (short)U16(rom, o + 4) >= 0 && (short)U16(rom, o + 6) >= 0;
                    if (InRom(rom, U32(rom, o + 16))) people.Add(new[] { Offset(rom, o + 16), visible ? rom[map + 0x14] : -1 });
                }
            }
        }
        people.Sort((a, b) => a[0].CompareTo(b[0]));
        var shops = new List<int[]>();
        for (int i = 0; i < people.Count; i++) {
            if (people[i][1] < 0) continue;
            // Uno script finisce al più tardi dove comincia quello di un altro personaggio.
            int next = i + 1;
            while (next < people.Count && people[next][0] == people[i][0]) next++;
            int limit = Math.Min(people[i][0] + 256, next < people.Count ? people[next][0] : rom.Length) - 5;
            for (int p = people[i][0]; p <= limit; p++) {
                if (rom[p] != 0xD9 || !InRom(rom, U32(rom, p + 1))) continue;
                var shop = new List<int> { people[i][1] };
                int item, o = Offset(rom, p + 1);
                for (; o + 2 <= rom.Length && (item = U16(rom, o)) > 0 && item < 1024 && shop.Count < 200; o += 2) shop.Add(item);
                if (shop.Count > 1 && o + 2 <= rom.Length && U16(rom, o) == 0) shops.Add(shop.ToArray());
            }
        }
        return shops.ToArray();
    }

    // Nome scritto nella ROM: servono solo lettere, cifre e spazi.
    public static string Text(byte[] rom, uint pointer) {
        var s = new System.Text.StringBuilder();
        for (int o = InRom(rom, pointer) ? (int)(pointer - 0x08000000) : rom.Length; o < rom.Length && rom[o] != 0xFF && s.Length < 24; o++) {
            int c = rom[o];
            s.Append(c == 0 ? ' ' : c >= 0xA1 && c <= 0xAA ? (char)('0' + c - 0xA1) : c >= 0xBB && c <= 0xD4 ? (char)('A' + c - 0xBB) : c >= 0xD5 && c <= 0xEE ? (char)('a' + c - 0xD5) : '?');
        }
        return s.ToString();
    }
}
'@

# Simboli usati dal bridge. "lit": un valore che il codice cita (indirizzo di variabile o di routine);
# "code": una routine riconosciuta dal suo codice; "rel": un simbolo più uno scostamento.
# Gli indirizzi sono quelli della ROM di riferimento (StartAB 5/12/2026).
$KaizoSymbolDefs = [ordered]@{
    move_table      = @{ kind = 'lit'; ref = 0x0862B8CC }
    species_anchor  = @{ kind = 'lit'; ref = 0x0864E82C }
    species_table   = @{ kind = 'rel'; base = 'species_anchor'; ref = 0x0864E8A4 }
    startup_cb      = @{ kind = 'lit'; ref = 0x08165A19 }
    field_cb        = @{ kind = 'code'; ref = 0x081683FC; thumb = $true }
    gmain           = @{ kind = 'lit'; ref = 0x03006AEC }
    saveblock1_ptr  = @{ kind = 'lit'; ref = 0x030055EC }
    party_high      = @{ kind = 'lit'; ref = 0x0202924C }
    party_low       = @{ kind = 'lit'; ref = 0x02028FF4 }
    battle_flags    = @{ kind = 'lit'; ref = 0x020003C0 }
    live_battle     = @{ kind = 'lit'; ref = 0x0200044A }
    battle_info_anchor = @{ kind = 'lit'; ref = 0x0200C03C }
    battle_info     = @{ kind = 'rel'; base = 'battle_info_anchor'; ref = 0x0200D2F2 }
    weather_anchor  = @{ kind = 'lit'; ref = 0x02000D54 }
    weather         = @{ kind = 'rel'; base = 'weather_anchor'; ref = 0x02000F64 }
    tracker_lead    = @{ kind = 'lit'; ref = 0x0203FD00 }
    # Per il diario della run: mappa corrente (gMapHeader, luogo a +0x14), nomi dei luoghi (8 byte per luogo, nome a +4)
    # e tabella oggetti (0x30 byte per oggetto, nome a +0x18).
    map_header      = @{ kind = 'lit'; ref = 0x02000FF0 }
    mapsec_names    = @{ kind = 'lit'; ref = 0x08BE9554 }
    item_table      = @{ kind = 'lit'; ref = 0x08600338 }
    # Per i negozi delle megapietre: tabella dei gruppi di mappe.
    map_groups      = @{ kind = 'lit'; ref = 0x08DAF664 }
    # also: impronte delle stesse routine compilate in altro modo (StartAB 2026-12-15), provate uguali eseguendole.
    rival_1 = @{ kind = 'code'; ref = 0x081D7528; also = 'ec7f18b5df10c0c9' }; rival_2 = @{ kind = 'code'; ref = 0x081D7540; also = '9ab902f8c0c207e5' }
    rival_3 = @{ kind = 'code'; ref = 0x081D7544 }; rival_4 = @{ kind = 'code'; ref = 0x081D7558 }
    rival_5 = @{ kind = 'code'; ref = 0x081D75E4 }; rival_6 = @{ kind = 'code'; ref = 0x081B6678 }
    rival_7 = @{ kind = 'code'; ref = 0x081B5D30; also = 'b6553f146d1af927' }; rival_8 = @{ kind = 'code'; ref = 0x081B5DA4; also = '5ed22522c4e63444' }
    rival_9 = @{ kind = 'code'; ref = 0x081B4E14; also = 'cda5446823718c69' }; rival_10 = @{ kind = 'code'; ref = 0x081B4F68 }
}

# Impronta "hash:posizione" -> dove compare (-1 se più volte); manca se non compare.
function Find-KaizoSigs([byte[]]$Normalized, [string[]]$Sigs) {
    $hashes = [uint64[]]@($Sigs | ForEach-Object { [Convert]::ToUInt64(($_ -split ':')[0], 16) } | Sort-Object -Unique)
    $found = [KaizoMapEngine]::Find($Normalized, $hashes); $where = @{}
    foreach ($s in $Sigs) { $h = [Convert]::ToUInt64(($s -split ':')[0], 16); if ($found.ContainsKey($h)) { $where[$s] = $found[$h] } }
    return $where
}

function Get-KaizoSha256 {
    param([byte[]]$Bytes)
    return -join ([Security.Cryptography.SHA256]::Create().ComputeHash($Bytes) | ForEach-Object { $_.ToString('x2') })
}

function ConvertTo-KaizoGbaOffset([long]$Address) { return [int]($Address -band 0x01FFFFFF) }

# Solo per chi mantiene il progetto: crea KaizoSignatures.json da una ROM di Poly già verificata.
function New-KaizoSignatures {
    param([byte[]]$ReferenceRom, [string]$Label)
    $n = [KaizoMapEngine]::Normalize($ReferenceRom)
    $raw = @{}
    foreach ($name in $KaizoSymbolDefs.Keys) {
        $d = $KaizoSymbolDefs[$name]
        if ($d.kind -eq 'lit') { $raw[$name] = [KaizoMapEngine]::LiteralWindows($ReferenceRom, $n, [uint32]$d.ref) }
        elseif ($d.kind -eq 'code') { $raw[$name] = @([KaizoMapEngine]::Hash($n, (ConvertTo-KaizoGbaOffset $d.ref)).ToString('x16') + ':0') }
    }
    # Restano solo le impronte che nella ROM di riferimento compaiono una volta sola.
    $where = Find-KaizoSigs $n @($raw.Values | ForEach-Object { $_ })
    $out = [ordered]@{ reference = $Label; symbols = [ordered]@{} }
    foreach ($name in $KaizoSymbolDefs.Keys) {
        $d = $KaizoSymbolDefs[$name]; $e = [ordered]@{ kind = $d.kind; ref = ('0x{0:X8}' -f $d.ref) }
        if ($d.kind -eq 'rel') { $e.base = $d.base; $e.offset = $d.ref - $KaizoSymbolDefs[$d.base].ref }
        else { $e.sigs = @($raw[$name] | Where-Object { $where[$_] -ge 0 } | Select-Object -Unique | Select-Object -First 60) }
        if ($d.also) { $e.sigs += @($d.also | ForEach-Object { "${_}:0" }) }
        $out.symbols[$name] = $e
    }
    return $out
}

# Ritrova ogni simbolo nella ROM data. Restituisce nome -> indirizzo, oppure $null se non trovato con certezza.
function Resolve-KaizoSymbols {
    param([byte[]]$Rom, $Signatures)
    $n = [KaizoMapEngine]::Normalize($Rom)
    $where = Find-KaizoSigs $n @($Signatures.symbols.PSObject.Properties | ForEach-Object { $_.Value.sigs } | Where-Object { $_ })
    $map = [ordered]@{}
    foreach ($p in $Signatures.symbols.PSObject.Properties) {
        $name = $p.Name; $e = $p.Value; $ref = [Convert]::ToUInt32($e.ref.Substring(2), 16); $value = $null
        $hits = @($e.sigs | Where-Object { $_ -and $where[$_] -ge 0 })
        switch ($e.kind) {
            'lit' {
                # Maggioranza netta (almeno due terzi) fra i valori dello stesso tipo di memoria.
                $votes = @($hits | ForEach-Object { [KaizoMapEngine]::LiteralAt($Rom, $where[$_], [int]($_ -split ':')[1]) } |
                    Where-Object { ($_ -shr 24) -eq ($ref -shr 24) })
                $best = $votes | Group-Object | Sort-Object Count -Descending | Select-Object -First 1
                if ($best -and $best.Count * 3 -ge $votes.Count * 2) { $value = [long]$best.Name }
                # Codice riscritto attorno a tutti gli usi: resta valido l'indirizzo vecchio se il codice lo cita ancora.
                elseif ([KaizoMapEngine]::CountLiteral($Rom, $ref) -gt 0) { $value = [long]$ref }
            }
            'code' { if ($hits.Count -eq 1) { $value = 0x08000000L + $where[$hits[0]] } }
            'rel' { if ($null -ne $map[$e.base]) { $value = $map[$e.base] + [long]$e.offset } }
        }
        $map[$name] = $value
    }
    return $map
}

function Read-KaizoRomU32([byte[]]$Rom, [long]$Address) { return [BitConverter]::ToUInt32($Rom, (ConvertTo-KaizoGbaOffset $Address)) }

# Le città coi negozi, nell'ordine in cui si visitano, col loro numero di luogo: il nome scritto nella ROM può cambiare
# (il 15/12 Viridian City è WONKA MART). Gli altri luoghi restano col nome della ROM, in fondo.
$KaizoCities = @(0x59, 'Viridian'), @(0x5A, 'Pewter'), @(0x5B, 'Cerulean'), @(0x5D, 'Vermilion'), @(0x5C, 'Lavender'),
    @(0x5E, 'Celadon'), @(0x5F, 'Fuchsia'), @(0x62, 'Saffron'), @(0x60, 'Cinnabar')

# Le megapietre in vendita, città per città: "Pewter:Absolite,Banettite;Cerulean:..."; $null se la ROM non lo dice.
function Get-KaizoMegaShops([byte[]]$Rom, $Map) {
    if ($null -eq $Map.map_groups -or $null -eq $Map.item_table -or $null -eq $Map.mapsec_names) { return $null }
    $shops = @{}
    foreach ($shop in [KaizoMapEngine]::FindShops($Rom, (ConvertTo-KaizoGbaOffset $Map.map_groups))) {
        $stones = @($shop | Select-Object -Skip 1 | ForEach-Object { [KaizoMapEngine]::Text($Rom, (Read-KaizoRomU32 $Rom ($Map.item_table + 0x30 * $_ + 0x18))) } | Where-Object { $_ -match '^[A-Z][a-z]+ite( [XYZ])?$' })
        if ($stones) { $shops[$shop[0]] = @($shops[$shop[0]]) + $stones | Where-Object { $_ } | Select-Object -Unique }
    }
    $known = @($KaizoCities | ForEach-Object { $_[0] })
    $cities = $KaizoCities + @($shops.Keys | Where-Object { $_ -notin $known } | Sort-Object | ForEach-Object { , @($_, [KaizoMapEngine]::Text($Rom, (Read-KaizoRomU32 $Rom ($Map.mapsec_names + 8 * $_ + 4)))) })
    $text = @($cities | Where-Object { $shops[$_[0]] } | ForEach-Object { "$($_[1]):$($shops[$_[0]] -join ',')" }) -join ';'
    return $(if ($text) { $text })
}

# Il file Lua letto dal bridge, per una ROM precisa: indirizzi e "checks" (parole della ROM che la riconoscono).
# Lancia un errore se manca qualcosa di indispensabile; le parti facoltative mancanti spengono solo la loro funzione.
# Label: il nome della ROM nello storico delle run (per esempio startab-20261215); senza, "rom-" e l'inizio dello SHA-256.
function Write-KaizoBridgeMap {
    param([byte[]]$Rom, [string]$Path, [string]$Label, [string]$SignaturesPath = (Join-Path $PSScriptRoot 'KaizoSignatures.json'))
    $signatures = [IO.File]::ReadAllText($SignaturesPath) | ConvertFrom-Json
    $map = Resolve-KaizoSymbols -Rom $Rom -Signatures $signatures
    if ([Text.Encoding]::ASCII.GetString($Rom, 0xAC, 4) -ne 'BPRE') { throw 'La ROM non è basata su Pokémon Rossofuoco USA.' }
    $required = 'move_table', 'species_table', 'startup_cb', 'field_cb', 'gmain', 'saveblock1_ptr', 'party_high', 'party_low', 'battle_flags', 'live_battle', 'tracker_lead'
    $missing = @($required | Where-Object { $null -eq $map[$_] })
    if ($missing.Count) { throw "Il tracker non riconosce questa ROM: non trovo $($missing -join ', ')." }
    $hex = { param($v) '0x{0:X8}' -f [long]$v }
    $word = { param($a) & $hex (Read-KaizoRomU32 $Rom $a) }
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('-- Creato da KaizoOfflineITA per una ROM precisa: non modificare a mano.')
    $lines.Add('return {')
    $sha = Get-KaizoSha256 $Rom
    if ($Label -notmatch '^[A-Za-z0-9_.-]+$') { $Label = 'rom-' + $sha.Substring(0, 8) }
    $lines.Add("    rom_label = '$Label',")
    $lines.Add("    rom_sha256 = '$sha',")
    # Per schiudere le uova il bridge risponde come il sito, nella sua casella dei comandi.
    $box = [KaizoMapEngine]::FindHostMailbox($Rom)
    $map['egg_mailbox'] = if ($box -ge 0) { $box } else { $null }
    $shiny = [KaizoMapEngine]::FindShinyGetter($Rom)
    $map['shiny_getter'] = if ($shiny -ge 0) { $shiny } else { $null }
    # Uovo Wonka (tipo 43), dalla settimana del 15/12: nello script delle uova speciali c'è il confronto fra VAR_4093 e 43.
    $map['wonka_egg'] = [Text.Encoding]::GetEncoding(28591).GetString($Rom).IndexOf(-join [char[]](0x21, 0x93, 0x40, 43, 0, 6, 1), [StringComparison]::Ordinal) -ge 0
    # Se i negozi non si leggono, il tracker usa il suo catalogo: la ROM parte lo stesso.
    $map['mega_shops'] = try { Get-KaizoMegaShops $Rom $map } catch { $null }
    foreach ($name in $required + 'battle_info', 'weather', 'map_header', 'mapsec_names', 'item_table', 'egg_mailbox') {
        if ($name -in 'startup_cb', 'field_cb' -or $null -eq $map[$name]) { continue }
        $lines.Add("    $name = $(& $hex $map[$name]),")
    }
    if ($map.wonka_egg) { $lines.Add('    wonka_egg = true,') }
    # Dove si comprano le megapietre in questa ROM: il tracker lo mostra al posto del catalogo, che è di una settimana sola.
    if ($map.mega_shops) { $lines.Add("    mega_shops = '$($map.mega_shops)',") }
    # Valori dei callback di gMain: indirizzi Thumb, con il bit 0 acceso.
    $lines.Add("    cb_startup = $(& $hex ($map.startup_cb -bor 1)),")
    $lines.Add("    cb_field = $(& $hex ($map.field_cb -bor 1)),")
    $startup = $map.startup_cb -band -2; $field = $map.field_cb -band -2
    $checks = 0x080000AC, $map.move_table, $map.species_table, ($map.species_table + 4), $startup, $field
    $lines.Add('    checks = {' + (($checks | ForEach-Object { '{' + (& $hex $_) + ',' + (& $word $_) + '}' }) -join ',') + '},')
    # Il pronostico del rivale replica routine di Poly: solo se le ritroviamo tutte uguali.
    $rival = 1..10 | ForEach-Object { $map["rival_$_"] }
    if (@($rival | Where-Object { $null -eq $_ }).Count -eq 0) {
        $lines.Add('    rival = {' + (($rival | ForEach-Object { '{' + (& $hex $_) + ',' + (& $word $_) + '}' }) -join ',') + '},')
    }
    # Lo shiny con lo shinyModifier solo se la ROM lo calcola così: le parole del codice ritrovato, a indirizzi
    # multipli di 4 perché mGBA legge così le parole.
    if ($null -ne $map.shiny_getter) {
        $words = for ($a = $map.shiny_getter -band -4; $a -lt $map.shiny_getter + 32; $a += 4) { '{' + (& $hex $a) + ',' + (& $word $a) + '}' }
        $lines.Add('    shiny = {' + ($words -join ',') + '},')
    }
    $lines.Add('}')
    [IO.File]::WriteAllLines($Path, $lines, (New-Object System.Text.UTF8Encoding($false)))
    return $map
}
