// SUNKORA ROLEPLAY — original development gamemode, not the full RP release.
// Session-only chat and roleplay features. No account database or legacy assets.
#pragma semicolon 1
#pragma rational Float

#define SUNKORA_MAX_PLAYERS 1000
#define MAX_IGNORED_PLAYERS 12
#define MAX_CHAT_TEXT 120
#define CHAT_COOLDOWN_MS 850

#define COLOR_WHITE 0xEEEEEEFF
#define COLOR_ACCENT 0xC4A2FFFF
#define COLOR_HINT 0xAABBD0FF
#define COLOR_ERROR 0xFF8585FF
#define COLOR_PM 0x9CD7FFFF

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

public OnGameModeInit()
{
    SetGameModeText("SUNKORA | Development");
    AddPlayerClass(7, 1742.0, -1862.0, 13.5, 90.0, 0, 0, 0, 0, 0, 0);
    return 1;
}

public OnPlayerConnect(playerid)
{
    ResetChatState(playerid);
    SendClientMessage(playerid, COLOR_ACCENT, "Welcome to SUNKORA test server.");
    SendClientMessage(playerid, COLOR_HINT, "Type /help for commands. Progress is not saved yet.");
    return 1;
}

public OnPlayerDisconnect(playerid, reason)
{
    ClearDisconnectedReferences(playerid);
    ResetChatState(playerid);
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
    return 0; // Unknown command: let the server process it normally.
}
