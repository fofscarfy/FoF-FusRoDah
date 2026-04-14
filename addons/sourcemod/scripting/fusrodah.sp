#include <sourcemod>
#include <sdktools>
#include <sdkhooks>

#define WINDUP_TIME 0.6
#define MOVEMENT_DISABLED (1 << 3)

public Plugin myinfo = {
    name = "FusRoDah",
    author = "Scarfy",
    description = "Turns players into Dragonborn.",
    version = "1.0.0",
    url = "https://example.com"
};

Handle g_cooldown[64];
Handle g_stageAttack[64];

ConVar g_enabled;
ConVar g_damage;
ConVar g_force;
ConVar g_vertForce;
ConVar g_propDamage;
ConVar g_propForce;
ConVar g_propVertForce;
ConVar g_range;
ConVar g_spread;
ConVar g_verticalRange;
ConVar g_cooldownTime;

float g_sqrRange;

public void OnPluginStart() {
    g_enabled = CreateConVar("frd_enabled", "0", "Enables the Fus Ro Dah plugin.");
    g_damage = CreateConVar("frd_damage", "25", "Sets the amount of damage done to entities in range.");
    g_force = CreateConVar("frd_force", "500", "Sets the horizontal speed added to objects in range.");
    g_vertForce = CreateConVar("frd_vertforce", "300", "Sets the vertical speed to add to the object.");
    g_propDamage = CreateConVar("frd_propdamage", "255", "Sets the amount of damage done to props in range.");
    g_propForce = CreateConVar("frd_propforce", "5000", "Sets the horizontal velocity to launch props.");
    g_propVertForce = CreateConVar("frd_propvertforce", "1250", "Sets the vertical velocity to launch props.");
    g_range = CreateConVar("frd_range", "300", "Sets how far in front of the player to check.");
    g_spread = CreateConVar("frd_spread", "0.5", "Adjusts how wide of a spread in front of the player to check.");
    g_verticalRange = CreateConVar("frd_verticalrange", "100", "Adjusts how high or low to search for players.");
    g_cooldownTime = CreateConVar("frd_cooldown", "10.0", "Adjusts how long you have to wait between calls.");

    HookConVarChange(g_enabled, OnEnableDisable);

    AddFileToDownloadsTable("sound/frd/frd.wav")
    PrecacheSound("frd/frd.wav", true);

    if (g_enabled.BoolValue) OnEnable();
}

public void OnPluginEnd() {
    if (g_enabled.BoolValue) OnDisable();
}

public void OnMapStart() {
    AddFileToDownloadsTable("sound/frd/frd.wav")
    PrecacheSound("frd/frd.wav", true);
}

public void OnEnableDisable(ConVar enabled, const char[] oldValue, const char[] newValue) {
    enabled.BoolValue ? OnEnable() : OnDisable();
}

public void OnEnable() {
    HookEvent("player_death", Event_PlayerDeath);
    
    char classname[64];
    for (int i = 1; i <= MaxClients; i++) {
        NullOutTimers(i);
        if (IsValidEntity(i) && IsClientInGame(i) && !IsFakeClient(i)) {
            GetEntityClassname(i, classname, sizeof(classname));
            if (StrEqual(classname, "player")) SDKHook(i, SDKHook_PreThinkPost, Hook_PreThinkPost);
        }
    }
}

public void OnDisable() {
    UnhookEvent("player_death", Event_PlayerDeath);
    
    char classname[64];
    for (int i = 1; i <= MaxClients; i++) {
        NullOutTimers(i);
        if (IsValidEntity(i) && IsClientInGame(i) && !IsFakeClient(i)) {
            GetEntityClassname(i, classname, sizeof(classname));
            if (StrEqual(classname, "player")) SDKUnhook(i, SDKHook_PreThinkPost, Hook_PreThinkPost);
        }
    }
}

public void Event_PlayerDeath(Event event, const char[] name, bool dontBroadcast) {
    int userid = event.GetInt("userid");
    int player = GetClientOfUserId(userid);

    NullOutTimers(player);
}

public void OnClientPutInServer(int client) {
    char classname[64];
    if (IsValidEntity(client) && IsClientInGame(client) && !IsFakeClient(client)) {
        NullOutTimers(client);
        GetEntityClassname(client, classname, sizeof(classname));
        if (StrEqual(classname, "player")) SDKHook(client, SDKHook_PreThinkPost, Hook_PreThinkPost);
    }
}

public void OnClientDisconnect(int client) {
    NullOutTimers(client);
}

public void NullOutTimers(int player) {
    if (g_cooldown[player]) {
        delete g_cooldown[player];
        g_cooldown[player] = null;
    }

    if (g_stageAttack[player]) {
        delete g_stageAttack[player];
        g_stageAttack[player] = null;
    }
}

public void Hook_PreThinkPost(int client) {
    // Pre-checks
    if (!g_enabled.BoolValue || g_cooldown[client]) return;
    if (!(IsValidEntity(client) && IsClientInGame(client))) return;
    if (!IsPlayerAlive(client)) return;

    // Checking for frd input
    int buttons = GetClientButtons(client);
    if (!(buttons & IN_WALK)) return;

    // Handle cooldown logic
    int clientRef = EntIndexToEntRef(client);
    g_cooldown[client] = CreateTimer(g_cooldownTime.FloatValue, Timer_ResetCooldown, clientRef);

    // Handle FusRoDah logic
    g_stageAttack[client] = CreateTimer(WINDUP_TIME, Timer_FusRoDah, EntIndexToEntRef(client));

    // Play sound
    EmitSoundToAll("frd/frd.wav", client);
}

public Action Timer_ResetCooldown(Handle timer, int clientRef) {
    int client = EntRefToEntIndex(clientRef);

    // If player is still in game, null cooldown timer
    // Timer should auto delete so fine not to delete.
    if (IsValidEntity(client) && IsClientInGame(client)) g_cooldown[client] = null;

    return Plugin_Handled;
}

public Action Timer_FusRoDah(Handle timer, int clientRef) {
    int client = EntRefToEntIndex(clientRef);
    if (!IsValidEntity(client) || !IsClientInGame(client)) return Plugin_Handled;
    if (!IsPlayerAlive(client)) return Plugin_Handled;
    
    // Again should auto-delete here
    g_stageAttack[client] = null

    float pos[3], ang[3], fwd[3];
    GetClientEyePosition(client, pos);
    GetClientEyeAngles(client, ang);
    GetAngleVectors(ang, fwd, NULL_VECTOR, NULL_VECTOR);

    // Make vector horizontal
    fwd[2] = 0.0; NormalizeVector(fwd, fwd);

    g_sqrRange = g_range.FloatValue * g_range.FloatValue;

    for (int i = 1; i <= GetMaxEntities(); i++) {
        if (i == client) continue;
        if (!FastQualify(i)) continue;
        if (!InBounds(i, pos, fwd)) continue;
        ApplyFusRoDah(i, client, pos);
    }

    return Plugin_Handled;
}

public bool FastQualify(int entity) {
    if (!IsValidEntity(entity)) return false;

    char classname[64];
    GetEntityClassname(entity, classname, sizeof(classname));

    if (entity > MaxClients) {
        if (StrContains(classname, "prop_physics") == -1) return false;
    } else {
        if (!StrEqual(classname, "fof_bot") && !StrEqual(classname, "player")) return false;
    }

    return true;
}

public bool InBounds(int entity, float pos[3], float fwd[3]) {
    float entpos[3];
    GetEntPropVector(entity, Prop_Data, "m_vecOrigin", entpos);

    // Vertical range
    if (FloatAbs(entpos[2] - pos[2]) > g_verticalRange.FloatValue) return false;

    // Horizontal range
    float delta[3];
    MakeVectorFromPoints(pos, entpos, delta);
    delta[2] = 0.0;
    float sqrDist = GetVectorDotProduct(delta, delta);
    if (sqrDist < 0.001 || sqrDist > g_sqrRange) return false;

    // In cone
    float normDelta[3];
    NormalizeVector(delta, normDelta);
    if (GetVectorDotProduct(fwd, normDelta) < g_spread.FloatValue) return false;

    return true;
}

public void ApplyFusRoDah(int entity, int origin, float pos[3]) {
    char classname[64];
    GetEntityClassname(entity, classname, sizeof(classname));
    bool isPlayer = StrEqual(classname, "player");

    float entpos[3];
    GetEntPropVector(entity, Prop_Data, "m_vecOrigin", entpos);
    float delta[3];
    MakeVectorFromPoints(pos, entpos, delta);
    delta[2] = 0.0;
    float velVec[3];
    NormalizeVector(delta, velVec);
    ScaleVector(velVec, isPlayer ? g_force.FloatValue : g_propForce.FloatValue);
    velVec[2] = isPlayer ? g_vertForce.FloatValue : g_propVertForce.FloatValue;

    if (isPlayer) SetEntPropVector(entity, Prop_Data, "m_vecBaseVelocity", velVec);
    else if (!(GetEntProp(entity, Prop_Data, "m_spawnflags") & MOVEMENT_DISABLED)) TeleportEntity(entity, NULL_VECTOR, NULL_VECTOR, velVec);

    SDKHooks_TakeDamage(entity, origin, origin, isPlayer ? g_damage.FloatValue : g_propDamage.FloatValue, DMG_SONIC);
}