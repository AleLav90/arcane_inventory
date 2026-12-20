InvConfig = {}

-- Default for new players. See locales/languages.json.
InvConfig.Locale = 'en'
InvConfig.FallbackLocale = 'en'

-- =========================================================================
-- MODALITÀ FRAMEWORK & AUTO-BRIDGE UNIVERSALE
-- =========================================================================
-- 'auto'       -> Rileva da solo: arcane_core > qbx_core > qb-core > es_extended > standalone
-- 'standalone' -> Forza modalità Standalone pura (usa license: FiveM e tabella SQL interna)
-- 'esx'        -> Forza ESX (es_extended)
-- 'qb'         -> Forza QBCore (qb-core)
-- 'qbox'       -> Forza Qbox (qbx_core)
-- 'arcane'     -> Forza Arcane Core (arcane_core)
InvConfig.Framework = 'auto'

-- Opzioni UI, Branding e Funzioni Standalone (su server non-Arcane)
InvConfig.Standalone = {
    -- Testo brand mostrato accanto al logo in alto a sinistra (modificabile liberamente senza toccare l'HTML!)
    BrandTitle = 'ARCANE // SURVIVAL GEAR',
    -- Etichetta badge mostrata sotto il nome giocatore in modalità Standalone pura
    DefaultRoleLabel = 'Sopravvissuto',
    -- Contanti mostrati di default in modalità Standalone pura (se non usi un framework economico)
    DefaultCash = 0,
    -- Mostra la valuta "Rottami" nella barra superiore: 'auto' (solo su arcane_core), true, oppure false
    ShowScrapCurrency = 'auto',
    -- Abilita l'albero Abilità RPG integrato (Forza +peso max, Medicina +cure) salvato su SQL anche fuori da arcane_core!
    -- 'auto' = attivo su arcane_core, disattivato su ESX/QB/Standalone (imposta true se vuoi le Abilità ovunque!)
    EnableBuiltinSkills = 'auto',
    -- Permette di aprire il Bagagliaio premendo TAB dietro qualsiasi veicolo aperto (quando arcane_scavenge non gestisce il veicolo)
    EnableBuiltinVehicleTrunk = true,
    -- Richiede le chiavi veicolo nell'inventario/portachiavi per aprire il bagagliaio di veicoli chiusi
    RequireKeyForLockedTrunk = true
}

-- Tasti e Capienza Base
InvConfig.OpenKey = 'TAB'
InvConfig.SecondaryOpenKey = 'F2'

-- Tema HUD predefinito per i giocatori che non hanno ancora scelto una variante ('default' | 'tactical' | 'glass' | 'wasteland' | 'crystal' | 'journal' | 'tacticalpro')
InvConfig.DefaultTheme = 'default'

-- Modalità Privacy Identità negli Scambi / Passaggio Oggetti (Anti-Metagame RP):
-- 'anonymous'   -> Mostra SEMPRE "Sconosciuto [#ID]" o "Individuo Mascherato [#ID]" (Zero Metagame - Consigliato RP)
-- 'masked_only' -> Nasconde il nome solo se il giocatore indossa una maschera, altrimenti mostra il nome RP
-- 'show_names'  -> Mostra sempre il nome del personaggio
InvConfig.PlayerPrivacyMode = 'anonymous'
InvConfig.BaseMaxSlots = 35
InvConfig.BaseMaxWeight = 30000 -- 30.0 kg in grammi
InvConfig.StrengthBonusPerLevel = 3000 -- +3.0 kg per livello skill 'strength'
InvConfig.HotbarSlots = 5

-- Limiti Tecnici & Distanze di Validazione Server Centralizzati
InvConfig.Limits = {
    MaxSanitizeSlots     = 120,  -- Limite massimo slot accettati per qualsiasi contenitore / stash
    MaxDropExpandedSlots = 60,   -- Espansione massima slot borsa a terra (es. loot morte Tarkov completo)
    KeyringSlots         = 10,   -- Capienza slot Portachiavi Auto persistente
    KeyringMaxWeight     = 5000, -- Peso massimo Portachiavi Auto (in grammi)
    TradeMaxSlots        = 12,   -- Massimo slot contemporanei nel tavolo di Scambio Sicuro
    TradeMaxDistance     = 3.8,  -- Distanza massima interazione scambio / consegna oggetti (in metri)
    WorldStashDistance   = 6.0,  -- Distanza massima validata lato server per Armadi / Depositi del Mondo
    VehicleStashDistance = 6.5,  -- Distanza massima validata lato server per Bagagliaio / Portaoggetti
    StashSaveDebounceMs  = 250   -- Coalescing coda salvataggi MySQL per contenitore (in millisecondi)
}

-- Borse a Terra (Drops)
InvConfig.DropProp = `prop_med_bag_01b`
InvConfig.DropInteractDistance = 2.5
InvConfig.DropDespawnSeconds = 1800 -- 30 minuti
InvConfig.DropMaxSlots = 25
InvConfig.DropMaxWeight = 60000

-- Oggetti iniziali per i nuovi personaggi / giocatori al primo ingresso
InvConfig.StarterItems = {
    { name = 'water',             count = 3 },
    { name = 'canned_beans',      count = 3 },
    { name = 'bandage',           count = 3 },
    { name = 'WEAPON_KNIFE',      count = 1 },
    { name = 'WEAPON_FLASHLIGHT', count = 1 },
}

-- Vestiario iniziale indossato di default al primo ingresso (imposta {} se non vuoi abiti iniziali)
InvConfig.StarterEquipment = {
    body = 'jacket_survivor',
    legs = 'pants_cargo',
    feet = 'boots_trekking'
}

-- Oggetti protetti che non vengono persi alla morte né mostrati durante una perquisizione
InvConfig.ProtectedItems = {
    ['id_card'] = true
}

-- =========================================================================
-- VALUTE IN TASCA LOOTABILI & INTERATTIVE (LA BANCA È SEMPRE PROTETTA)
-- =========================================================================
-- Le valute restano account nativi del framework nella barra in alto (zero slot occupati nello zaino!),
-- ma diventano tangibili in RP: perquisibili, perdute alla morte in mazzette auto-convertite,
-- consegnabili mano-a-mano, depositabili nelle casse/bagagliai e scambiabili cliccando sui badge in alto.
InvConfig.Currencies = {
    Enabled = true,
    Order = { 'cash', 'dirty_money', 'scrap' },
    Accounts = {
        cash = {
            enabled        = true,
            label          = 'Contanti',
            icon           = '💵',
            prefix         = '$',
            suffix         = '',
            tokenItem      = '__currency_cash',
            showBadge      = 'always', -- 'always' | 'when_positive' | false
            searchable     = true,     -- Perquisibile con [TAB] / /search
            dropOnDeathPct = 100,      -- Percentuale (0-100) rilasciata nella borsa a terra alla morte
            allowGive      = true,     -- Consegnabile a giocatore vicino cliccando sul badge
            allowDrop      = true,     -- Posabile a terra cliccando sul badge
            allowStash     = true,     -- Depositabile in Casse / Bagagliai cliccando sul badge
            allowTrade     = true      -- Offribile nel tavolo di Scambio Sicuro
        },
        dirty_money = {
            enabled        = true,
            label          = 'Soldi Sporchi',
            icon           = '🩸',
            prefix         = '$',
            suffix         = '',
            tokenItem      = '__currency_dirty',
            showBadge      = 'always',
            searchable     = true,
            dropOnDeathPct = 100,
            allowGive      = true,
            allowDrop      = true,
            allowStash     = true,
            allowTrade     = true
        },
        scrap = {
            enabled        = true,
            label          = 'Rottami',
            icon           = '🔩',
            prefix         = '',
            suffix         = ' Rottami',
            tokenItem      = '__currency_scrap',
            showBadge      = 'always',
            searchable     = true,
            dropOnDeathPct = 100,
            allowGive      = true,
            allowDrop      = true,
            allowStash     = true,
            allowTrade     = true
        }
    }
}

-- =========================================================================
-- MORTE STILE TARKOV & PERQUISIZIONE DIRETTA GIOCATORI (ADATTABILE PER SERVER RP)
-- =========================================================================
InvConfig.DeathAndSearch = {
    -- Modalità rilascio bottino alla morte / respawn:
    -- 'tarkov'         -> Rilascia Inventario + Equipaggiamento Tattico (Zaino e Giberna cadono PIENI col loro contenuto interno! Portachiavi Auto protetto)
    -- 'inventory_only' -> Rilascia solo i 35 slot dello zaino centrale, mantenendo tutti i vestiti indossati
    -- 'keep_all'       -> Non rilascia nulla alla morte (per server Soft RP ospedalieri)
    DeathLootMode = 'tarkov',

    -- Rilascio automatico borsa a terra al respawn ospedaliero:
    -- 'auto'  -> Attivo in automatico in modalità Standalone pura quando non c'è uno script ambulance esterno (su ESX/QB chiama l'export DropPlayerLootOnDeath o imposta true)
    -- true    -> Rilascia sempre la borsa Tarkov nel punto di morte quando il giocatore rinasce lontano (>15m) dal luogo del decesso
    -- false   -> Disattivato (gestito interamente dal tuo script medico tramite ClearInventory / DropPlayerLootOnDeath)
    AutoDropOnRespawn = 'auto',

    -- Quando muori in modalità 'tarkov', riassegna gli abiti civili base (StarterEquipment) così non rinasci in mutande in RP
    RestoreStarterClothesOnDeath = true,

    -- Quali slot equipaggiamento sono saccheggiabili in Perquisizione Diretta e cadono alla morte in modalità 'tarkov'
    -- ('keys' resta SEMPRE protetto; 'legs' e 'feet' di default sono false per evitare personaggi nudi nei server RP, metti true per full-strip)
    LootableEquipmentSlots = {
        back  = true,  -- Zaino indossato (cade/viene preso CON tutto il suo contenuto interno!)
        ammo  = true,  -- Borsello / Giberna munizioni (cade/viene presa CON tutte le munizioni dentro!)
        head  = true,  -- Elmetto / Cappello
        face  = true,  -- Maschera / Antigas
        body  = true,  -- Corpetto Tattico / Giacca
        hands = true,  -- Guanti
        radio = true,  -- Radio
        map   = true,  -- Mappa
        legs  = false, -- Pantaloni civili (imposta true se vuoi che siano saccheggiabili)
        feet  = false  -- Scarpe civili (imposta true se vuoi che siano saccheggiabili)
    },

    -- Perquisizione Diretta dal vivo premendo [TAB] (o comando /perquisisci /search) vicino a un giocatore
    EnableDirectSearch = true,
    SearchDistance = 2.6,
    SearchProgressMs = 2400,          -- Durata barra animazione perquisizione RP (in millisecondi)
    NotifyTargetOnSearch = true,      -- Avvisa in modo anonimo il giocatore: "Qualcuno ti sta perquisendo!"

    -- Condizioni RP in cui un giocatore può essere perquisito dal vivo:
    AllowSearchWhenDownedOrDead = true, -- Quando è a terra ferito (bleedout / laststand) o morto
    AllowSearchWhenHandsUp      = true, -- Durante una rapina RP quando ha le mani alzate
    AllowSearchWhenCuffed       = true, -- Quando è ammanettato / legato (Polizia o Fazioni)
    RequireWeaponForHandsUpSearch = false, -- Se true, per perquisire chi ha le mani alzate devi avere un'arma in mano

    -- Tasto rapido integrato [X] per Alzare/Abbassare le Mani in RP (imposta false se il server usa già un altro script handsup)
    EnableBuiltinHandsUpKey = true,
    HandsUpKey = 'X'
}

-- Capienza Bagagliaio e Portaoggetti per Veicoli (salvati automaticamente su MySQL per targa!)
InvConfig.VehicleStorage = {
    EnableGloveboxInVehicle = true,
    Glovebox = { slots = 8, maxWeight = 10000 }, -- 8 slot, 10.0 kg
    DefaultTrunk = { slots = 20, maxWeight = 45000 },
    TrunkByClass = {
        [0]  = { slots = 16, maxWeight = 35000 },  -- Compacts
        [1]  = { slots = 24, maxWeight = 55000 },  -- Sedans
        [2]  = { slots = 32, maxWeight = 85000 },  -- SUVs
        [3]  = { slots = 18, maxWeight = 40000 },  -- Coupes
        [4]  = { slots = 22, maxWeight = 50000 },  -- Muscle
        [5]  = { slots = 16, maxWeight = 35000 },  -- Sports Classics
        [6]  = { slots = 16, maxWeight = 35000 },  -- Sports
        [7]  = { slots = 12, maxWeight = 25000 },  -- Super
        [9]  = { slots = 34, maxWeight = 95000 },  -- Off-road (Kamacho, Rebel)
        [10] = { slots = 45, maxWeight = 180000 }, -- Industrial
        [11] = { slots = 36, maxWeight = 110000 }, -- Utility
        [12] = { slots = 40, maxWeight = 140000 }, -- Vans / Furgoni
        [17] = { slots = 28, maxWeight = 75000 },  -- Service
        [18] = { slots = 28, maxWeight = 80000 },  -- Emergency
        [19] = { slots = 40, maxWeight = 150000 }, -- Military
        [20] = { slots = 50, maxWeight = 220000 }, -- Commercial / Camion
    },
    -- Override opzionali per singolo modello veicolo
    TrunkByModel = {
        ['issi2']       = { slots = 16, maxWeight = 35000 },
        ['regina']      = { slots = 24, maxWeight = 55000 },
        ['voodoo2']     = { slots = 22, maxWeight = 50000 },
        ['sultan']      = { slots = 20, maxWeight = 45000 },
        ['dune']        = { slots = 20, maxWeight = 45000 },
        ['kuruma2']     = { slots = 20, maxWeight = 45000 },
        ['rebel']       = { slots = 34, maxWeight = 95000 },
        ['bodhi2']      = { slots = 34, maxWeight = 95000 },
        ['rancherxl']   = { slots = 34, maxWeight = 95000 },
        ['sandking']    = { slots = 34, maxWeight = 95000 },
        ['kamacho']     = { slots = 34, maxWeight = 95000 },
        ['freecrawler'] = { slots = 34, maxWeight = 95000 },
        ['surfer2']     = { slots = 36, maxWeight = 115000 },
        ['youga2']      = { slots = 40, maxWeight = 140000 },
    }
}

-- Armadi, Casse e Depositi Persistenti nel Mondo (salvati su DB anche dopo il riavvio!)
InvConfig.WorldStashes = {
    {
        id = 'sandy_outpost_locker',
        label = 'Armadio Personale Avamposto',
        coords = vec4(1964.65, 3818.42, 33.43, 210.0),
        prop = `p_cs_locker_01_s`,
        slots = 35,
        maxWeight = 80000,
        personal = true
    },
    {
        id = 'paleto_camp_locker',
        label = 'Armadio Personale Paleto',
        coords = vec4(-251.12, 6333.85, 32.43, 135.0),
        prop = `p_cs_locker_01_s`,
        slots = 35,
        maxWeight = 80000,
        personal = true
    },
    {
        id = 'ls_shelter_locker',
        label = 'Armadio Personale Rifugio Sud',
        coords = vec4(301.95, -581.80, 43.26, 160.0),
        prop = `p_cs_locker_01_s`,
        propSpawn = true,
        slots = 35,
        maxWeight = 80000,
        personal = true
    }
}
