#ifndef TICKSCALPER_BUILDINFO_MQH
#define TICKSCALPER_BUILDINFO_MQH

// Immutable v0.4.0 candidate identity. Every output record carries these values.
// The compiled binary's own hash is NOT embedded; it is recorded externally
// in RELEASE_MANIFEST.md and linked to datasets through STR1_BUILD_ID.
#define STR1_BUILD_ID          "STR1_OBSERVER_0.4.0"
#define STR1_SCHEMA_VERSION    "STR1_SCHEMA_4.0"
#define STR1_CONFIG_ID         "STR1_TICK_MOMENTUM_PROVISIONAL_002"
#define STR1_REQUIRED_SYMBOL_PREFIX "EURUSD"
#define STR1_COMPANY_TOKEN_EXNESS   "Exness"
#define STR1_COMPANY_TOKEN_TICKMILL "Tickmill"

#endif // TICKSCALPER_BUILDINFO_MQH
