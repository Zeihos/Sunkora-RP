// SUNKORA ROLEPLAY — original development gamemode, not the full RP release.
// Session-only chat and roleplay features. No account database or legacy assets.
#pragma semicolon 1
#pragma rational Float

#define SUNKORA_MAX_PLAYERS 1000
#define MAX_IGNORED_PLAYERS 12
#define MAX_CHAT_TEXT 120
#define CHAT_COOLDOWN_MS 850

// Temporary, in-memory economy. Never treat these balances as persistent money.
#define START_CASH 500
#define MAX_CASH 10000000
#define MAX_PAYMENT 50000
#define MAX_ENERGY 100
#define WORK_ENERGY_COST 20
#define WORK_COOLDOWN_MS 60000
#define PAYMENT_COOLDOWN_MS 1500
#define WATER_PRICE 35
#define MAX_WATER 5
#define JOB_NONE 0
#define JOB_COURIER 1
#define JOB_MECHANIC 2
#define JOB_CLEANER 3

#define COLOR_WHITE 0xEEEEEEFF
#define COLOR_ACCENT 0xC4A2FFFF
#define COLOR_HINT 0xAABBD0FF
#define COLOR_ERROR 0xFF8585FF
#define COLOR_PM 0x9CD7FFFF
#define COLOR_ECONOMY 0xA6E7A8FF

native SetGameModeText(const text[]);
native AddPlayerClass(modelid, Float:x, Float:y, Float:z, Float:angle, w1, a1, w2, a2, w3, a3);
native SendClientMessage(playerid, color, const message[]);
native GetPlayerName(playerid, name[], len);
native SetPlayerInterior(playerid, interior);
native SetPlayerVirtualWorld(playerid, world);
native SetPlayerPos(playerid, Float:x, Float:y, Float:z);
native GetPlayerPos(playerid, &Float:x, &Float:y, &Float:z);
native Float:GetPlayerDistanceFromPoint(playerid, Float:x, Float:y, Float:z);
native GetPlayerInterior(playerid);
native GetPlayerVirtualWorld(playerid);
native IsPlayerConnected(playerid);
native GetTickCount();
native SetPlayerCheckpoint(playerid, Float:x, Float:y, Float:z, Float:size);
native DisablePlayerCheckpoint(playerid);
native IsPlayerInRangeOfPoint(playerid, Float:radius, Float:x, Float:y, Float:z);
native ResetPlayerMoney(playerid);
native GivePlayerMoney(playerid, amount);
native random(max);
native format(output[], len, const fmt[], {Float,_}:...);

forward OnGameModeInit();
forward OnPlayerConnect(playerid);
forward OnPlayerDisconnect(playerid, reason);
forward OnPlayerText(playerid, text[]);
forward OnPlayerCommandText(playerid, cmdtext[]);

new gMessages[SUNKORA_MAX_PLAYERS];
new gLastChatTick[SUNKORA_MAX_PLAYERS];
new gReplyTarget[SUNKORA_MAX_PLAYERS];
new gIgnored[SUNKORA_MAX_PLAYERS][MAX_IGNORED_PLAYERS];

// Economy and inventory are reset on every disconnect. Registration is not yet implemented.
new gCash[SUNKORA_MAX_PLAYERS];
new gTransferableCash[SUNKORA_MAX_PLAYERS];
new gEnergy[SUNKORA_MAX_PLAYERS];
new gWater[SUNKORA_MAX_PLAYERS];
new gJob[SUNKORA_MAX_PLAYERS];
new gEarned[SUNKORA_MAX_PLAYERS];
new gLastWorkTick[SUNKORA_MAX_PLAYERS];
new gLastPayTick[SUNKORA_MAX_PLAYERS];

main() {}

stock Exact(const a[], const b[])
{
    new i = 0;
    while (a[i] != 0 && b[i] != 0)
    {
        if (a[i] != b[i]) return 0;
        i++;
    }
    return a[i] == 0 && b[i] == 0;
}

stock HasArgs(const input[], const command[])
{
    new i = 0;
    while (command[i] != 0)
    {
        if (input[i] != command[i]) return 0;
        i++;
    }
    return input[i] == 32 && input[i + 1] != 0;
}

stock IsOnline(playerid)
{
    return playerid >= 0 && playerid < SUNKORA_MAX_PLAYERS && IsPlayerConnected(playerid);
}

// Parses a decimal player ID followed by zero or more spaces and optional text.
// Negative IDs, overflow, non-numeric IDs and trailing tokens are rejected.
stock ReadPlayerId(const input[], start, &playerid, &next)
{
    while (input[start] == 32) start++;
    new count = 0, value = 0;
    while (input[start] >= '0' && input[start] <= '9')
    {
        if (++count > 3) return 0;
        value = value * 10 + input[start] - '0';
        start++;
    }
    if (!count || value >= SUNKORA_MAX_PLAYERS) return 0;
    if (input[start] != 0 && input[start] != 32) return 0;
    while (input[start] == 32) start++;
    playerid = value;
    next = start;
    return 1;
}

// Do not reuse ignored IDs or /reply targets after disconnect/reconnect.
stock ResetChatState(playerid)
{
    gMessages[playerid] = 0;
    gLastChatTick[playerid] = -1;
    gReplyTarget[playerid] = -1;
    for (new i = 0; i < MAX_IGNORED_PLAYERS; i++) gIgnored[playerid][i] = -1;
    return 1;
}

stock ClearDisconnectedReferences(playerid)
{
    for (new p = 0; p < SUNKORA_MAX_PLAYERS; p++)
    {
        if (!IsPlayerConnected(p) || p == playerid) continue;
        if (gReplyTarget[p] == playerid) gReplyTarget[p] = -1;
        for (new i = 0; i < MAX_IGNORED_PLAYERS; i++)
            if (gIgnored[p][i] == playerid) gIgnored[p][i] = -1;
    }
    return 1;
}

stock IgnoredSlot(owner, target)
{
    for (new i = 0; i < MAX_IGNORED_PLAYERS; i++)
        if (gIgnored[owner][i] == target) return i;
    return -1;
}

stock CheckChatCooldown(playerid)
{
    new now = GetTickCount();
    new last = gLastChatTick[playerid];
    if (last >= 0 && now >= last && now - last < CHAT_COOLDOWN_MS)
    {
        SendClientMessage(playerid, COLOR_ERROR, "Please slow down: wait before sending another message.");
        return 0;
    }
    gLastChatTick[playerid] = now;
    return 1;
}

stock LocalMessage(playerid, color, const message[])
{
    new Float:x, Float:y, Float:z;
    if (!GetPlayerPos(playerid, x, y, z)) return 0;
    new interior = GetPlayerInterior(playerid);
    new world = GetPlayerVirtualWorld(playerid);
    for (new p = 0; p < SUNKORA_MAX_PLAYERS; p++)
    {
        if (!IsPlayerConnected(p)) continue;
        if (GetPlayerInterior(p) != interior || GetPlayerVirtualWorld(p) != world) continue;
        if (GetPlayerDistanceFromPoint(p, x, y, z) <= 25.0)
            SendClientMessage(p, color, message);
    }
    return 1;
}

stock CopyMessage(const source[], start, dest[], limit)
{
    new i = 0;
    while (source[start] != 0 && i < limit - 1)
        dest[i++] = source[start++];
    dest[i] = 0;
    return i;
}

stock RoleplayAction(playerid, const command[], offset, kind)
{
    new name[25], text[MAX_CHAT_TEXT + 1], message[180];
    if (!CopyMessage(command, offset, text, sizeof(text)))
    {
        SendClientMessage(playerid, COLOR_HINT, "Usage: /me, /do or /b followed by text.");
        return 1;
    }
    if (!CheckChatCooldown(playerid)) return 1;
    GetPlayerName(playerid, name, sizeof(name));
    if (kind == 0)
        format(message, sizeof(message), "* %s %s", name, text);
    else if (kind == 1)
        format(message, sizeof(message), "* %s (%s)", text, name);
    else
        format(message, sizeof(message), "(( %s: %s ))", name, text);
    LocalMessage(playerid, COLOR_ACCENT, message);
    gMessages[playerid]++;
    return 1;
}

stock SendPrivateMessage(playerid, target, const body[])
{
    if (!IsOnline(target) || target == playerid)
    {
        SendClientMessage(playerid, COLOR_ERROR, "Player not found or invalid recipient.");
        return 0;
    }
    if (IgnoredSlot(target, playerid) != -1 || IgnoredSlot(playerid, target) != -1)
    {
        SendClientMessage(playerid, COLOR_ERROR, "Private messages are blocked by an ignore list.");
        return 0;
    }
    if (!CheckChatCooldown(playerid)) return 0;

    new sender[25], receiver[25], message[180];
    GetPlayerName(playerid, sender, sizeof(sender));
    GetPlayerName(target, receiver, sizeof(receiver));
    format(message, sizeof(message), "[PM to %s] %s", receiver, body);
    SendClientMessage(playerid, COLOR_PM, message);
    format(message, sizeof(message), "[PM from %s] %s", sender, body);
    SendClientMessage(target, COLOR_PM, message);
    gReplyTarget[playerid] = target;
    gReplyTarget[target] = playerid;
    gMessages[playerid]++;
    return 1;
}

stock SetIgnore(playerid, target, enabled)
{
    if (!IsOnline(target) || target == playerid)
    {
        SendClientMessage(playerid, COLOR_ERROR, "Player not found or invalid target.");
        return 1;
    }
    new slot = IgnoredSlot(playerid, target);
    new name[25], message[105];
    GetPlayerName(target, name, sizeof(name));
    if (!enabled)
    {
        if (slot == -1)
        {
            SendClientMessage(playerid, COLOR_HINT, "Player was not ignored.");
            return 1;
        }
        gIgnored[playerid][slot] = -1;
        format(message, sizeof(message), "You no longer ignore %s.", name);
    }
    else
    {
        if (slot != -1)
        {
            SendClientMessage(playerid, COLOR_HINT, "Player is already ignored.");
            return 1;
        }
        slot = IgnoredSlot(playerid, -1);
        if (slot == -1)
        {
            SendClientMessage(playerid, COLOR_ERROR, "Ignore list is full (12 players).");
            return 1;
        }
        gIgnored[playerid][slot] = target;
        if (gReplyTarget[playerid] == target) gReplyTarget[playerid] = -1;
        format(message, sizeof(message), "You now ignore %s.", name);
    }
    SendClientMessage(playerid, COLOR_HINT, message);
    return 1;
}


// ------------------- Starter economy (session-only) -------------------

stock UpdateCashDisplay(playerid)
{
    ResetPlayerMoney(playerid);
    GivePlayerMoney(playerid, gCash[playerid]);
    return 1;
}

stock ResetEconomyState(playerid)
{
    gCash[playerid] = START_CASH;
    gTransferableCash[playerid] = 0; // Starter grant cannot be transferred.
    gEnergy[playerid] = MAX_ENERGY;
    gWater[playerid] = 0;
    gJob[playerid] = JOB_NONE;
    gEarned[playerid] = 0;
    gLastWorkTick[playerid] = -1;
    gLastPayTick[playerid] = -1;
    return 1;
}

stock JobLabel(job, label[], size)
{
    switch (job)
    {
        case JOB_COURIER: format(label, size, "Courier");
        case JOB_MECHANIC: format(label, size, "Mechanic");
        case JOB_CLEANER: format(label, size, "Cleaner");
        default: format(label, size, "Unemployed");
    }
    return 1;
}

stock SetWorkCheckpoint(playerid)
{
    switch (gJob[playerid])
    {
        case JOB_COURIER: SetPlayerCheckpoint(playerid, 1742.0, -1862.0, 13.5, 5.0);
        case JOB_MECHANIC: SetPlayerCheckpoint(playerid, 1820.0, -1884.0, 13.5, 5.0);
        case JOB_CLEANER: SetPlayerCheckpoint(playerid, 1725.0, -1810.0, 13.5, 5.0);
        default: DisablePlayerCheckpoint(playerid);
    }
    return 1;
}

stock IsAtWork(playerid)
{
    if (GetPlayerInterior(playerid) != 0 || GetPlayerVirtualWorld(playerid) != 0) return 0;
    switch (gJob[playerid])
    {
        case JOB_COURIER: return IsPlayerInRangeOfPoint(playerid, 8.0, 1742.0, -1862.0, 13.5);
        case JOB_MECHANIC: return IsPlayerInRangeOfPoint(playerid, 8.0, 1820.0, -1884.0, 13.5);
        case JOB_CLEANER: return IsPlayerInRangeOfPoint(playerid, 8.0, 1725.0, -1810.0, 13.5);
    }
    return 0;
}

stock WorkSalary(job)
{
    switch (job)
    {
        case JOB_COURIER: return 85;
        case JOB_MECHANIC: return 120;
        case JOB_CLEANER: return 95;
    }
    return 0;
}

// Only a positive, complete decimal value within the per-transfer limit is accepted.
// Checking the digit count before multiplying prevents overflow on malicious input.
stock ReadPaymentAmount(const input[], start, &amount)
{
    while (input[start] == 32) start++;
    new digits = 0, value = 0;
    while (input[start] >= '0' && input[start] <= '9')
    {
        if (++digits > 5) return 0;
        value = value * 10 + input[start] - '0';
        start++;
    }
    while (input[start] == 32) start++;
    if (!digits || input[start] != 0 || value <= 0 || value > MAX_PAYMENT) return 0;
    amount = value;
    return 1;
}

stock ChangeJob(playerid, job)
{
    if (job < JOB_NONE || job > JOB_CLEANER) return 0;
    gJob[playerid] = job;
    SetWorkCheckpoint(playerid);
    new label[24], notice[115];
    JobLabel(job, label, sizeof(label));
    format(notice, sizeof(notice), "Selected job: %s. Follow the checkpoint and use /work.", label);
    if (job == JOB_NONE)
        format(notice, sizeof(notice), "You left your job. Use /jobs to choose another.");
    SendClientMessage(playerid, COLOR_ECONOMY, notice);
    return 1;
}

stock PerformWork(playerid)
{
    if (gJob[playerid] == JOB_NONE)
    {
        SendClientMessage(playerid, COLOR_HINT, "Choose a job first: /jobs and /job courier.");
        return 1;
    }
    if (!IsAtWork(playerid))
    {
        SendClientMessage(playerid, COLOR_ERROR, "You must be near your job checkpoint in world 0.");
        return 1;
    }
    if (gEnergy[playerid] < WORK_ENERGY_COST)
    {
        SendClientMessage(playerid, COLOR_ERROR, "Not enough energy. Buy and drink water near /spawn.");
        return 1;
    }
    new now = GetTickCount(), last = gLastWorkTick[playerid];
    if (last >= 0 && now >= last && now - last < WORK_COOLDOWN_MS)
    {
        new left = (WORK_COOLDOWN_MS - (now - last) + 999) / 1000;
        new notice[95];
        format(notice, sizeof(notice), "Work cooldown: %d seconds remaining.", left);
        SendClientMessage(playerid, COLOR_HINT, notice);
        return 1;
    }
    new salary = WorkSalary(gJob[playerid]);
    if (salary <= 0 || gCash[playerid] > MAX_CASH - salary)
    {
        SendClientMessage(playerid, COLOR_ERROR, "Your wallet is full; cannot receive the salary.");
        return 1;
    }

    gLastWorkTick[playerid] = now;
    gCash[playerid] += salary;
    gTransferableCash[playerid] += salary;
    gEarned[playerid] += salary;
    gEnergy[playerid] -= WORK_ENERGY_COST;
    UpdateCashDisplay(playerid);

    new label[24], notice[115];
    JobLabel(gJob[playerid], label, sizeof(label));
    format(notice, sizeof(notice), "%s work complete! +$%d. Energy: %d/100.", label, salary, gEnergy[playerid]);
    SendClientMessage(playerid, COLOR_ECONOMY, notice);
    return 1;
}

stock BuyWater(playerid)
{
    if (GetPlayerInterior(playerid) != 0 || GetPlayerVirtualWorld(playerid) != 0 ||
        !IsPlayerInRangeOfPoint(playerid, 15.0, 1742.0, -1862.0, 13.5))
    {
        SendClientMessage(playerid, COLOR_ERROR, "Water vendor is at the development spawn (/spawn).");
        return 1;
    }
    if (gWater[playerid] >= MAX_WATER)
    {
        SendClientMessage(playerid, COLOR_HINT, "Inventory is full (5 water bottles).");
        return 1;
    }
    if (gCash[playerid] < WATER_PRICE)
    {
        SendClientMessage(playerid, COLOR_ERROR, "Water costs $35. Not enough cash.");
        return 1;
    }
    // Spend the non-transferable starter allowance first.
    // Purchases must not make starter cash transferable.
    new starterCash = gCash[playerid] - gTransferableCash[playerid];
    if (starterCash < WATER_PRICE)
        gTransferableCash[playerid] -= WATER_PRICE - starterCash;
    gCash[playerid] -= WATER_PRICE;
    gWater[playerid]++;
    UpdateCashDisplay(playerid);
    SendClientMessage(playerid, COLOR_ECONOMY, "Bought 1 water bottle for $35. Use /drink.");
    return 1;
}

stock DrinkWater(playerid)
{
    if (gWater[playerid] <= 0)
    {
        SendClientMessage(playerid, COLOR_ERROR, "You have no water. Buy a bottle with /buywater.");
        return 1;
    }
    if (gEnergy[playerid] >= MAX_ENERGY)
    {
        SendClientMessage(playerid, COLOR_HINT, "Energy is already full.");
        return 1;
    }
    gWater[playerid]--;
    gEnergy[playerid] += 30;
    if (gEnergy[playerid] > MAX_ENERGY) gEnergy[playerid] = MAX_ENERGY;
    new notice[92];
    format(notice, sizeof(notice), "Drank water. Energy: %d/100. Bottles left: %d.", gEnergy[playerid], gWater[playerid]);
    SendClientMessage(playerid, COLOR_ECONOMY, notice);
    return 1;
}

stock PayPlayer(playerid, target, amount)
{
    if (!IsOnline(target) || target == playerid)
    {
        SendClientMessage(playerid, COLOR_ERROR, "Invalid recipient or offline player.");
        return 1;
    }
    if (amount <= 0 || amount > MAX_PAYMENT || gCash[playerid] < amount)
    {
        SendClientMessage(playerid, COLOR_ERROR, "Insufficient cash or invalid amount (1..50000).");
        return 1;
    }
    if (gTransferableCash[playerid] < amount)
    {
        SendClientMessage(playerid, COLOR_ERROR, "Starter grant is non-transferable. Earn money using /work.");
        return 1;
    }
    if (gCash[target] > MAX_CASH - amount)
    {
        SendClientMessage(playerid, COLOR_ERROR, "Recipient wallet would exceed the cash limit.");
        return 1;
    }
    new Float:x, Float:y, Float:z;
    if (GetPlayerInterior(playerid) != GetPlayerInterior(target) ||
        GetPlayerVirtualWorld(playerid) != GetPlayerVirtualWorld(target) ||
        !GetPlayerPos(playerid, x, y, z) ||
        GetPlayerDistanceFromPoint(target, x, y, z) > 8.0)
    {
        SendClientMessage(playerid, COLOR_ERROR, "Cash transfers require players to be within 8m in the same world.");
        return 1;
    }
    new now = GetTickCount(), last = gLastPayTick[playerid];
    if (last >= 0 && now >= last && now - last < PAYMENT_COOLDOWN_MS)
    {
        SendClientMessage(playerid, COLOR_ERROR, "Wait before sending another payment.");
        return 1;
    }
    gCash[playerid] -= amount;
    gTransferableCash[playerid] -= amount;
    gCash[target] += amount;
    gTransferableCash[target] += amount;
    gLastPayTick[playerid] = now;
    UpdateCashDisplay(playerid);
    UpdateCashDisplay(target);

    new targetName[25], senderName[25], notice[115];
    GetPlayerName(playerid, senderName, sizeof(senderName));
    GetPlayerName(target, targetName, sizeof(targetName));
    format(notice, sizeof(notice), "You paid $%d to %s (ID %d).", amount, targetName, target);
    SendClientMessage(playerid, COLOR_ECONOMY, notice);
    format(notice, sizeof(notice), "%s (ID %d) paid you $%d.", senderName, playerid, amount);
    SendClientMessage(target, COLOR_ECONOMY, notice);
    return 1;
}

// ----------------- End session-only economy -----------------

public OnGameModeInit()
{
    SetGameModeText("SUNKORA | Development");
    AddPlayerClass(7, 1742.0, -1862.0, 13.5, 90.0, 0, 0, 0, 0, 0, 0);
    return 1;
}

public OnPlayerConnect(playerid)
{
    ResetChatState(playerid);
    ResetEconomyState(playerid);
    UpdateCashDisplay(playerid);
    SendClientMessage(playerid, COLOR_ACCENT, "Welcome to SUNKORA test server.");
    SendClientMessage(playerid, COLOR_HINT, "Type /help for commands. Progress is not saved yet.");
    return 1;
}

public OnPlayerDisconnect(playerid, reason)
{
    ClearDisconnectedReferences(playerid);
    ResetChatState(playerid);
    ResetEconomyState(playerid);
    return 1;
}

public OnPlayerText(playerid, text[])
{
    if (text[0] == 0 || !CheckChatCooldown(playerid)) return 0;
    new name[25], message[180];
    GetPlayerName(playerid, name, sizeof(name));
    format(message, sizeof(message), "%s: %s", name, text);
    LocalMessage(playerid, COLOR_WHITE, message);
    gMessages[playerid]++;
    return 0; // Prevent default global chat from leaking across virtual worlds.
}

public OnPlayerCommandText(playerid, cmdtext[])
{
    if (Exact(cmdtext, "/help"))
    {
        SendClientMessage(playerid, COLOR_ACCENT, "RP: /me /do /b /try /roll | Communication: /pm /reply /ignore /unignore");
        SendClientMessage(playerid, COLOR_HINT, "Economy: /balance /pay /jobs /job /work /inventory /buywater /drink");
        SendClientMessage(playerid, COLOR_HINT, "Other: /rules /spawn /stats. Chat radius: 25m; 850ms flood cooldown.");
        return 1;
    }
    if (Exact(cmdtext, "/rules"))
    {
        SendClientMessage(playerid, COLOR_WHITE, "Respect others. No cheats, harassment or exploits.");
        SendClientMessage(playerid, COLOR_HINT, "This is a development server. Final rules will be published later.");
        return 1;
    }
    if (Exact(cmdtext, "/spawn"))
    {
        SetPlayerInterior(playerid, 0);
        SetPlayerVirtualWorld(playerid, 0);
        SetPlayerPos(playerid, 1742.0, -1862.0, 13.5);
        SendClientMessage(playerid, COLOR_HINT, "Moved to development spawn.");
        return 1;
    }
    if (Exact(cmdtext, "/stats"))
    {
        new message[90];
        format(message, sizeof(message), "Messages this session: %d | Ignored slots: %d", gMessages[playerid], MAX_IGNORED_PLAYERS);
        SendClientMessage(playerid, COLOR_WHITE, message);
        format(message, sizeof(message), "Wallet: $%d | Transferable: $%d | Work earned: $%d", gCash[playerid], gTransferableCash[playerid], gEarned[playerid]);
        SendClientMessage(playerid, COLOR_ECONOMY, message);
        return 1;
    }
    if (Exact(cmdtext, "/me") || HasArgs(cmdtext, "/me"))
    {
        return RoleplayAction(playerid, cmdtext, 4, 0);
    }
    if (Exact(cmdtext, "/do") || HasArgs(cmdtext, "/do"))
    {
        return RoleplayAction(playerid, cmdtext, 4, 1);
    }
    if (Exact(cmdtext, "/b") || HasArgs(cmdtext, "/b"))
    {
        return RoleplayAction(playerid, cmdtext, 3, 2);
    }
    if (Exact(cmdtext, "/try") || HasArgs(cmdtext, "/try"))
    {
        new text[MAX_CHAT_TEXT + 1], message[180], name[25];
        if (!CopyMessage(cmdtext, 5, text, sizeof(text)))
        {
            SendClientMessage(playerid, COLOR_HINT, "Usage: /try <action>");
            return 1;
        }
        if (!CheckChatCooldown(playerid)) return 1;
        GetPlayerName(playerid, name, sizeof(name));
        if (random(2) == 0)
            format(message, sizeof(message), "* %s tries: %s [SUCCESS]", name, text);
        else
            format(message, sizeof(message), "* %s tries: %s [FAILED]", name, text);
        LocalMessage(playerid, COLOR_ACCENT, message);
        gMessages[playerid]++;
        return 1;
    }
    if (Exact(cmdtext, "/roll"))
    {
        if (!CheckChatCooldown(playerid)) return 1;
        new name[25], message[100];
        GetPlayerName(playerid, name, sizeof(name));
        format(message, sizeof(message), "* %s rolls %d / 100.", name, random(100) + 1);
        LocalMessage(playerid, COLOR_ACCENT, message);
        gMessages[playerid]++;
        return 1;
    }
    if (Exact(cmdtext, "/pm") || HasArgs(cmdtext, "/pm"))
    {
        new target, start, body[MAX_CHAT_TEXT + 1];
        if (!ReadPlayerId(cmdtext, 4, target, start) || !CopyMessage(cmdtext, start, body, sizeof(body)))
        {
            SendClientMessage(playerid, COLOR_HINT, "Usage: /pm <player id> <message>");
            return 1;
        }
        SendPrivateMessage(playerid, target, body);
        return 1;
    }
    if (Exact(cmdtext, "/reply") || HasArgs(cmdtext, "/reply"))
    {
        new body[MAX_CHAT_TEXT + 1];
        if (!CopyMessage(cmdtext, 7, body, sizeof(body)))
        {
            SendClientMessage(playerid, COLOR_HINT, "Usage: /reply <message>");
            return 1;
        }
        SendPrivateMessage(playerid, gReplyTarget[playerid], body);
        return 1;
    }
    if (Exact(cmdtext, "/ignore") || HasArgs(cmdtext, "/ignore"))
    {
        new target, next;
        if (!ReadPlayerId(cmdtext, 8, target, next) || cmdtext[next] != 0)
        {
            SendClientMessage(playerid, COLOR_HINT, "Usage: /ignore <player id>");
            return 1;
        }
        return SetIgnore(playerid, target, 1);
    }
    if (Exact(cmdtext, "/unignore") || HasArgs(cmdtext, "/unignore"))
    {
        new target, next;
        if (!ReadPlayerId(cmdtext, 10, target, next) || cmdtext[next] != 0)
        {
            SendClientMessage(playerid, COLOR_HINT, "Usage: /unignore <player id>");
            return 1;
        }
        return SetIgnore(playerid, target, 0);
    }
    if (Exact(cmdtext, "/balance"))
    {
        new message[125];
        format(message, sizeof(message), "Wallet: $%d | Transferable: $%d | Energy: %d/100", gCash[playerid], gTransferableCash[playerid], gEnergy[playerid]);
        SendClientMessage(playerid, COLOR_ECONOMY, message);
        return 1;
    }
    if (Exact(cmdtext, "/inventory"))
    {
        new jobName[24], message[120];
        JobLabel(gJob[playerid], jobName, sizeof(jobName));
        format(message, sizeof(message), "Water bottles: %d/%d | Job: %s | Energy: %d/100", gWater[playerid], MAX_WATER, jobName, gEnergy[playerid]);
        SendClientMessage(playerid, COLOR_ECONOMY, message);
        return 1;
    }
    if (Exact(cmdtext, "/jobs") || Exact(cmdtext, "/job"))
    {
        SendClientMessage(playerid, COLOR_ACCENT, "Jobs: /job courier ($85) | /job mechanic ($120) | /job cleaner ($95)");
        SendClientMessage(playerid, COLOR_HINT, "Work near the marked checkpoint. Cooldown: 60s; cost: 20 energy.");
        SendClientMessage(playerid, COLOR_HINT, "Use /job none to quit a job.");
        return 1;
    }
    if (Exact(cmdtext, "/job courier")) return ChangeJob(playerid, JOB_COURIER);
    if (Exact(cmdtext, "/job mechanic")) return ChangeJob(playerid, JOB_MECHANIC);
    if (Exact(cmdtext, "/job cleaner")) return ChangeJob(playerid, JOB_CLEANER);
    if (Exact(cmdtext, "/job none")) return ChangeJob(playerid, JOB_NONE);
    if (Exact(cmdtext, "/work")) return PerformWork(playerid);
    if (Exact(cmdtext, "/buywater")) return BuyWater(playerid);
    if (Exact(cmdtext, "/drink")) return DrinkWater(playerid);

    if (Exact(cmdtext, "/pay") || HasArgs(cmdtext, "/pay"))
    {
        new target, next, amount;
        if (!ReadPlayerId(cmdtext, 5, target, next) || !ReadPaymentAmount(cmdtext, next, amount))
        {
            SendClientMessage(playerid, COLOR_HINT, "Usage: /pay <player ID> <amount 1..50000>.");
            return 1;
        }
        return PayPlayer(playerid, target, amount);
    }
    return 0; // Unknown command: let the server process it normally.
}
