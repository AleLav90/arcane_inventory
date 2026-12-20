ArcaneItems = {
    -- ========================
    -- ACQUA E BEVANDE
    -- ========================
    ['water'] = {
        name = 'water',
        label = 'Bottiglia d\'Acqua',
        weight = 500,
        stack = true,
        close = true,
        category = 'drink',
        icon = '💧',
        degrade = 0,
        description = 'Acqua potabile filtrata. Idrata efficacemente.',
        effects = { thirst = 38, temperature = -0.3 }
    },
    ['dirty_water'] = {
        name = 'dirty_water',
        label = 'Acqua Stagnante',
        weight = 500,
        stack = true,
        close = true,
        category = 'drink',
        icon = '🧪',
        description = 'Acqua non purificata. Disseta ma comporta rischio di infezione e radiazioni.',
        effects = { thirst = 22, infection = 12, radiation = 8 }
    },
    ['energy_drink'] = {
        name = 'energy_drink',
        label = 'Bevanda Energetica',
        weight = 350,
        stack = true,
        close = true,
        category = 'drink',
        icon = '⚡',
        description = 'Ripristina sete e garantisce una scarica immediata di stamina.',
        effects = { thirst = 28, stamina_boost = 45 }
    },
    ['hot_coffee'] = {
        name = 'hot_coffee',
        label = 'Caffè Bollente',
        weight = 350,
        stack = true,
        close = true,
        category = 'drink',
        icon = '☕',
        description = 'Riscalda il corpo nelle notti gelide e riduce la fatica.',
        effects = { thirst = 18, temperature = 1.2, stamina_boost = 25 }
    },

    -- ========================
    -- CIBO E RAZIONI
    -- ========================
    ['canned_beans'] = {
        name = 'canned_beans',
        label = 'Fagioli in Scatola',
        weight = 450,
        stack = true,
        close = true,
        category = 'food',
        icon = '🥫',
        description = 'Classico cibo a lunga conservazione per sopravvissuti.',
        effects = { hunger = 35, thirst = -4 }
    },
    ['cooked_meat'] = {
        name = 'cooked_meat',
        label = 'Carne Arrostita',
        weight = 400,
        stack = true,
        close = true,
        category = 'food',
        icon = '🥩',
        degrade = 10,
        description = 'Carne cotta sul fuoco da campo. Molto nutriente e calda.',
        effects = { hunger = 50, heal = 8, temperature = 0.6 }
    },
    ['raw_meat'] = {
        name = 'raw_meat',
        label = 'Carne Selvatica Cruda',
        weight = 480,
        stack = true,
        close = true,
        category = 'food',
        icon = '🥩',
        degrade = 20,
        description = 'Carne fresca ricavata dalla caccia. Cuocila su un Falò o braciere per evitare infezioni.',
        effects = { hunger = 18, infection = 15 }
    },
    ['raw_fish'] = {
        name = 'raw_fish',
        label = 'Pesce Fresco Crudo',
        weight = 420,
        stack = true,
        close = true,
        category = 'food',
        icon = '🐟',
        degrade = 20,
        description = 'Pesce appena pescato. Arrostiscilo sul fuoco per un pasto sano e nutriente.',
        effects = { hunger = 15, infection = 10 }
    },
    ['cooked_fish'] = {
        name = 'cooked_fish',
        label = 'Pesce Arrostito',
        weight = 360,
        stack = true,
        close = true,
        category = 'food',
        icon = '🐟',
        degrade = 10,
        description = 'Filetto di pesce arrostito alla brace. Leggero, idratante e nutriente.',
        effects = { hunger = 44, thirst = 6, heal = 6, temperature = 0.5 }
    },
    ['fresh_vegetables'] = {
        name = 'fresh_vegetables',
        label = 'Ortaggi Freschi Coltivati',
        weight = 320,
        stack = true,
        close = true,
        category = 'food',
        icon = '🥕',
        degrade = 12,
        description = 'Verdure sane raccolte da un orto di sopravvivenza. Nutrono e idratano senza rischi.',
        effects = { hunger = 34, thirst = 16, heal = 5 }
    },
    ['mre_ration'] = {
        name = 'mre_ration',
        label = 'Razione Militare MRE',
        weight = 750,
        stack = true,
        close = true,
        category = 'food',
        icon = '🍱',
        description = 'Pasto completo ad alto apporto calorico.',
        effects = { hunger = 75, thirst = 25, heal = 10 }
    },
    ['spoiled_food'] = {
        name = 'spoiled_food',
        label = 'Cibo Avariato',
        weight = 300,
        stack = true,
        close = true,
        category = 'food',
        icon = '🦠',
        description = 'Mangiare questa roba è un atto di pura disperazione.',
        effects = { hunger = 12, infection = 18 }
    },

    -- ========================
    -- MEDICINA E SOPRAVVIVENZA
    -- ========================
    ['bandage'] = {
        name = 'bandage',
        label = 'Benda Sterile',
        weight = 120,
        stack = true,
        close = true,
        category = 'medical',
        icon = '🩹',
        description = 'Ferma il sanguinamento leggero e cura piccole ferite.',
        effects = { bleeding = -2, heal = 15 }
    },
    ['medkit'] = {
        name = 'medkit',
        label = 'Kit Medico da Campo',
        weight = 900,
        stack = true,
        close = true,
        category = 'medical',
        icon = '🧰',
        description = 'Cura ferite gravi, arresta emorragie e può rianimare sopravvissuti a terra.',
        effects = { bleeding = -3, heal = 65, revive_capable = true }
    },
    ['antibiotics'] = {
        name = 'antibiotics',
        label = 'Antibiotici ad Ampio Spettro',
        weight = 150,
        stack = true,
        close = true,
        category = 'medical',
        icon = '💊',
        description = 'Combatte efficacemente le infezioni batteriche e virali.',
        effects = { infection = -45 }
    },
    ['radaway'] = {
        name = 'radaway',
        label = 'Sacca Anti-Radiazioni',
        weight = 300,
        stack = true,
        close = true,
        category = 'medical',
        icon = '☢️',
        description = 'Soluzione endovenosa chelante che rimuove le radiazioni accumulate.',
        effects = { radiation = -50, thirst = -8 }
    },
    ['adrenaline'] = {
        name = 'adrenaline',
        label = 'Siringa di Adrenalina',
        weight = 180,
        stack = true,
        close = true,
        category = 'medical',
        icon = '💉',
        description = 'Rianimazione d\'emergenza o sprint sovrumano temporaneo.',
        effects = { heal = 25, stamina_boost = 100, revive_capable = true }
    },

    -- ========================
    -- EQUIPAGGIAMENTO GDR INDOSSABILE (TESTA, VISO, CORPO, SPALLE, MANI, GAMBE, PIEDI)
    -- ========================
    ['cap_survivor'] = {
        name = 'cap_survivor',
        label = 'Berretto Logoro',
        weight = 200,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'head',
        icon = '🧢',
        clothing = {
            isProp = true,
            propIndex = 0,
            male = { drawable = 4, texture = 0 },
            female = { drawable = 4, texture = 0 }
        },
        description = 'Berretto con visiera. Trascinalo nello slot Testa per indossarlo.'
    },
    ['beanie_wool'] = {
        name = 'beanie_wool',
        label = 'Cuffia Termica di Lana',
        weight = 180,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'head',
        icon = '🧶',
        warmth = 0.6,
        clothing = {
            isProp = true,
            propIndex = 0,
            male = { drawable = 2, texture = 0 },
            female = { drawable = 2, texture = 0 }
        },
        description = 'Mantiene calda la testa nelle notti fredde (+0.6°C).'
    },
    ['helmet_tactical'] = {
        name = 'helmet_tactical',
        label = 'Elmetto Balistico',
        weight = 1350,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'head',
        icon = '🪖',
        armorBonus = 15,
        clothing = {
            isProp = true,
            propIndex = 0,
            male = { drawable = 117, texture = 0 },
            female = { drawable = 116, texture = 0 }
        },
        description = 'Casco protettivo militare per lo slot Testa (+15 Armatura max, protegge dai colpi critici alla testa finché integro). Riparabile.'
    },
    ['bandana_mask'] = {
        name = 'bandana_mask',
        label = 'Maschera Bandana',
        weight = 120,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'face',
        icon = '😷',
        warmth = 0.3,
        clothing = {
            component = 1,
            male = { drawable = 51, texture = 0 },
            female = { drawable = 51, texture = 0 }
        },
        description = 'Copre il volto da polvere e vento. Slot Viso.'
    },
    ['gas_mask'] = {
        name = 'gas_mask',
        label = 'Maschera Antigas con Filtro',
        weight = 950,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'face',
        icon = '🤿',
        degrade = 2,
        clothing = {
            component = 1,
            male = { drawable = 46, texture = 0 },
            female = { drawable = 46, texture = 0 }
        },
        description = 'Indossala nello slot Viso per ridurre dell\'85% radiazioni e agenti patogeni.'
    },
    ['jacket_survivor'] = {
        name = 'jacket_survivor',
        label = 'Giacca da Esploratore',
        weight = 950,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'body',
        icon = '🧥',
        warmth = 1.1,
        bonusWeight = 2000,
        clothing = {
            component = 11,
            male = { drawable = 248, texture = 0, undershirt = 15, arms = 14 },
            female = { drawable = 256, texture = 0, undershirt = 15, arms = 14 }
        },
        description = 'Giacca pesante resistente alle intemperie (+1.1°C, +2 kg tasche).'
    },
    ['vest_tactical'] = {
        name = 'vest_tactical',
        label = 'Corpetto Tattico Portapiastre',
        weight = 2400,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'body',
        icon = '🦺',
        armorBonus = 45,
        bonusWeight = 4000,
        clothing = {
            component = 11,
            male = { drawable = 220, texture = 0, undershirt = 15, arms = 4, bproof = 15 },
            female = { drawable = 230, texture = 0, undershirt = 15, arms = 3, bproof = 17 }
        },
        description = 'Vestiario tattico corazzato per lo slot Corpo (+45 Armatura max, +4 kg tasche, blocca morsi e colpi finché integro). Riparabile.'
    },
    ['backpack_small'] = {
        name = 'backpack_small',
        label = 'Zaino Escursionista',
        weight = 800,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'back',
        icon = '🎒',
        bonusWeight = 12000, -- +12 kg indossato sulle spalle
        bagStash = { slots = 12, maxWeight = 15000 }, -- Scomparto interno persistente da 12 slot / 15 kg!
        clothing = {
            component = 5,
            propModel = 'p_michael_backpack_s',
            male = { drawable = 45, texture = 0 },
            female = { drawable = 45, texture = 0 }
        },
        description = 'Indossalo nello slot Spalle (+12 kg) o aprilo per riporre oggetti nel suo scomparto persistente (12 slot).'
    },
    ['backpack_military'] = {
        name = 'backpack_military',
        label = 'Zaino Tattico Militare',
        weight = 1400,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'back',
        icon = '🎒',
        bonusWeight = 25000, -- +25 kg indossato sulle spalle
        bagStash = { slots = 20, maxWeight = 30000 }, -- Scomparto interno persistente da 20 slot / 30 kg!
        clothing = {
            component = 5,
            propModel = 'p_ld_heist_bag_s',
            male = { drawable = 82, texture = 0 },
            female = { drawable = 82, texture = 0 }
        },
        description = 'Indossalo sulle Spalle (+25 kg) o aprilo per usare il suo capiente scomparto persistente (20 slot).'
    },
    ['gloves_work'] = {
        name = 'gloves_work',
        label = 'Guanti da Lavoro in Pelle',
        weight = 220,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'hands',
        icon = '🧤',
        protectHands = true,
        clothing = {
            component = 3,
            male = { drawable = 30, texture = 0 },
            female = { drawable = 33, texture = 0 }
        },
        description = 'Proteggono le mani da tagli e infezioni frugando nei cassonetti. Slot Mani.'
    },
    ['gloves_tactical'] = {
        name = 'gloves_tactical',
        label = 'Guanti Tattici Rinforzati',
        weight = 260,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'hands',
        icon = '🧤',
        protectHands = true,
        warmth = 0.3,
        clothing = {
            component = 3,
            male = { drawable = 17, texture = 0 },
            female = { drawable = 19, texture = 0 }
        },
        description = 'Guanti militari antiscivolo e anti-taglio. Slot Mani.'
    },
    ['pants_cargo'] = {
        name = 'pants_cargo',
        label = 'Pantaloni Cargo Multitasche',
        weight = 650,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'legs',
        icon = '👖',
        bonusWeight = 2500,
        warmth = 0.4,
        clothing = {
            component = 4,
            male = { drawable = 86, texture = 0 },
            female = { drawable = 89, texture = 0 }
        },
        description = 'Pantaloni robusti con tasche laterali (+2.5 kg capacità). Slot Gambe.'
    },
    ['pants_military'] = {
        name = 'pants_military',
        label = 'Pantaloni Mimetici Rinforzati',
        weight = 800,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'legs',
        icon = '👖',
        bonusWeight = 4000,
        warmth = 0.6,
        clothing = {
            component = 4,
            male = { drawable = 97, texture = 0 },
            female = { drawable = 100, texture = 0 }
        },
        description = 'Pantaloni militari ad alta resistenza (+4.0 kg capacità). Slot Gambe.'
    },
    ['boots_trekking'] = {
        name = 'boots_trekking',
        label = 'Scarponi da Escursione',
        weight = 750,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'feet',
        icon = '🥾',
        warmth = 0.4,
        clothing = {
            component = 6,
            male = { drawable = 25, texture = 0 },
            female = { drawable = 25, texture = 0 }
        },
        description = 'Scarponi impermeabili ideali per terreni accidentati. Slot Piedi.'
    },
    ['boots_combat'] = {
        name = 'boots_combat',
        label = 'Anfibi Militari',
        weight = 900,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'feet',
        icon = '🥾',
        warmth = 0.5,
        armorBonus = 5,
        clothing = {
            component = 6,
            male = { drawable = 24, texture = 0 },
            female = { drawable = 24, texture = 0 }
        },
        description = 'Anfibi tattici con punta in acciaio (+5 Armatura max, proteggono le caviglie dagli Striscianti finché integri). Riparabile.'
    },
    ['tshirt_survivor'] = {
        name = 'tshirt_survivor',
        label = 'Maglietta Logora',
        weight = 300,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'body',
        icon = '👕',
        warmth = 0.2,
        clothing = {
            component = 11,
            male = { drawable = 0, texture = 2, undershirt = 15, arms = 0 },
            female = { drawable = 2, texture = 2, undershirt = 15, arms = 2 }
        },
        description = 'T-shirt leggera ma consumata dal sole e dalla polvere. Slot Corpo.'
    },
    ['hoodie_survivor'] = {
        name = 'hoodie_survivor',
        label = 'Felpa Pesante Scucita',
        weight = 650,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'body',
        icon = '🧥',
        warmth = 0.8,
        bonusWeight = 1000,
        clothing = {
            component = 11,
            male = { drawable = 7, texture = 0, undershirt = 15, arms = 4 },
            female = { drawable = 3, texture = 0, undershirt = 15, arms = 3 }
        },
        description = 'Felpa pesante con tasca frontale (+0.8°C, +1 kg tasche). Slot Corpo.'
    },
    ['jeans_worn'] = {
        name = 'jeans_worn',
        label = 'Jeans Logori Rinforzati',
        weight = 550,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'legs',
        icon = '👖',
        warmth = 0.3,
        bonusWeight = 1000,
        clothing = {
            component = 4,
            male = { drawable = 1, texture = 0 },
            female = { drawable = 1, texture = 0 }
        },
        description = 'Jeans resistenti adatti alle lunghe marce (+1.0 kg tasche). Slot Gambe.'
    },
    ['sneakers_worn'] = {
        name = 'sneakers_worn',
        label = 'Scarpe da Corsa Usurate',
        weight = 480,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'feet',
        icon = '👟',
        warmth = 0.2,
        clothing = {
            component = 6,
            male = { drawable = 1, texture = 0 },
            female = { drawable = 1, texture = 0 }
        },
        description = 'Scarpe leggere e silenziose, seppur consumate. Slot Piedi.'
    },
    ['boots_work'] = {
        name = 'boots_work',
        label = 'Stivali da Officina',
        weight = 820,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'feet',
        icon = '🥾',
        warmth = 0.4,
        clothing = {
            component = 6,
            male = { drawable = 12, texture = 0 },
            female = { drawable = 12, texture = 0 }
        },
        description = 'Stivali pesanti da lavoro resistenti a detriti e fango. Slot Piedi.'
    },

    -- ========================
    -- MATERIALI E CRAFTING
    -- ========================
    ['scrap_metal'] = {
        name = 'scrap_metal',
        label = 'Rottami Metallici',
        weight = 350,
        stack = true,
        close = false,
        category = 'material',
        icon = '🔩',
        description = 'Metallo riciclato utile per riparazioni e fabbricazione.'
    },
    ['cloth'] = {
        name = 'cloth',
        label = 'Stracci di Tessuto',
        weight = 100,
        stack = true,
        close = false,
        category = 'material',
        icon = '🧵',
        description = 'Tessuto pulibile utile per creare bende o vestiti.'
    },
    ['wood'] = {
        name = 'wood',
        label = 'Legna Secca',
        weight = 600,
        stack = true,
        close = false,
        category = 'material',
        icon = '🪵',
        description = 'Combustibile per falò e materiale da costruzione.'
    },
    ['electronics'] = {
        name = 'electronics',
        label = 'Componenti Elettronici',
        weight = 250,
        stack = true,
        close = false,
        category = 'material',
        icon = '📟',
        description = 'Schede e cavi recuperati da apparecchiature abbandonate.'
    },
    ['duct_tape'] = {
        name = 'duct_tape',
        label = 'Nastro Isolante Rinforzato',
        weight = 200,
        stack = true,
        close = true,
        category = 'material',
        icon = '🛠️',
        description = 'Ripara corazze, elmetti, armi e attrezzi danneggiati (usalo, clicca Ripara o trascinalo sull\'oggetto).'
    },
    ['plastic_scrap'] = {
        name = 'plastic_scrap',
        label = 'Frammenti di Plastica',
        weight = 110,
        stack = true,
        close = false,
        category = 'material',
        icon = '♻️',
        description = 'Plastica recuperabile per impugnature, contenitori e crafting.'
    },
    ['glass_shards'] = {
        name = 'glass_shards',
        label = 'Cocci di Vetro',
        weight = 140,
        stack = true,
        close = false,
        category = 'material',
        icon = '💎',
        description = 'Vetro frantumato utile per trappole improvvisate o lenti.'
    },
    ['nails_box'] = {
        name = 'nails_box',
        label = 'Scatola di Chiodi',
        weight = 280,
        stack = true,
        close = false,
        category = 'material',
        icon = '📌',
        description = 'Chiodi d\'acciaio indispensabili per barricate e costruzioni.'
    },
    ['wires'] = {
        name = 'wires',
        label = 'Cavi di Rame Strappati',
        weight = 160,
        stack = true,
        close = false,
        category = 'material',
        icon = '🔌',
        description = 'Fili elettrici recuperati da carcasse d\'auto ed elettrodomestici.'
    },
    ['rubber_hose'] = {
        name = 'rubber_hose',
        label = 'Tubo in Gomma',
        weight = 320,
        stack = true,
        close = false,
        category = 'material',
        icon = '➰',
        description = 'Tubo flessibile utile per travasare carburante o riparare motori.'
    },
    ['gunpowder'] = {
        name = 'gunpowder',
        label = 'Polvere da Sparo',
        weight = 200,
        stack = true,
        close = false,
        category = 'material',
        icon = '🧨',
        description = 'Composto esplosivo per fabbricare munizioni artigianali.'
    },
    ['lockpick'] = {
        name = 'lockpick',
        label = 'Grimaldello Artigianale',
        weight = 120,
        stack = true,
        close = true,
        category = 'gear',
        icon = '🗝️',
        description = 'Utile per forzare serrature e bagagliai bloccati.'
    },

    -- ========================
    -- COMPONENTI D'AUTO & ROTTAMI VEICOLI
    -- ========================
    ['old_engine'] = {
        name = 'old_engine',
        label = 'Vecchio Blocco Motore',
        weight = 6500,
        stack = false,
        close = false,
        category = 'material',
        icon = '⚙️',
        description = 'Motore arrugginito ma ricco di pistoni, ingranaggi e metallo pregiato.'
    },
    ['car_battery'] = {
        name = 'car_battery',
        label = 'Batteria d\'Auto Esausta',
        weight = 2800,
        stack = false,
        close = false,
        category = 'material',
        icon = '🔋',
        description = 'Contiene piombo, acido e celle ancora rigenerabili.'
    },
    ['spark_plugs'] = {
        name = 'spark_plugs',
        label = 'Candele d\'Accensione',
        weight = 240,
        stack = true,
        close = false,
        category = 'material',
        icon = '🕯️',
        description = 'Ricambio fondamentale per rimettere in moto vecchi veicoli.'
    },
    ['radiator_part'] = {
        name = 'radiator_part',
        label = 'Radiatore Forato',
        weight = 1750,
        stack = false,
        close = false,
        category = 'material',
        icon = '♨️',
        description = 'Componente di raffreddamento smontato da una carcassa d\'auto.'
    },
    ['vehicle_wheel'] = {
        name = 'vehicle_wheel',
        label = 'Ruota di Scorta Usurata',
        weight = 3400,
        stack = false,
        close = false,
        category = 'material',
        icon = '🛞',
        description = 'Pneumatico recuperato da un bagagliaio o da un relitto.'
    },
    ['fuel_can'] = {
        name = 'fuel_can',
        label = 'Tanica di Carburante',
        weight = 2600,
        stack = false,
        close = true,
        category = 'gear',
        icon = '⛽',
        description = 'Benzina preziosa recuperata dai serbatoi abbandonati.'
    },
    ['vehicle_key'] = {
        name = 'vehicle_key',
        label = 'Chiavi Veicolo',
        weight = 60,
        stack = false,
        close = true,
        category = 'gear',
        icon = '🔑',
        description = 'Chiave codificata per bloccare, sbloccare e avviare un veicolo assemblato.'
    },
    ['repair_kit'] = {
        name = 'repair_kit',
        label = 'Cassetta Attrezzi Meccanico',
        weight = 2200,
        stack = false,
        close = true,
        category = 'gear',
        icon = '🧰',
        degrade = 20,
        description = 'Set di chiavi inglesi e saldatore da campo per riparare motori e carrozzerie.'
    },
    ['vehicle_blueprint'] = {
        name = 'vehicle_blueprint',
        label = 'Progetto Meccanico Avanzato',
        weight = 120,
        stack = true,
        close = false,
        category = 'material',
        icon = '📜',
        description = 'Schemi tecnici rari indispensabili per assemblare fuoristrada pesanti e veicoli blindati.'
    },

    -- ========================
    -- SCARTI, BEVANDE USATE & SPAZZATURA CASSONETTI
    -- ========================
    ['half_soda'] = {
        name = 'half_soda',
        label = 'Lattina di Bibita a Metà',
        weight = 200,
        stack = true,
        close = true,
        category = 'drink',
        icon = '🥤',
        description = 'Sgasata e tiepida, ma meglio che morire disidratati.',
        effects = { thirst = 15, infection = 4 }
    },
    ['stale_snack'] = {
        name = 'stale_snack',
        label = 'Snack Confezionato Stantio',
        weight = 160,
        stack = true,
        close = true,
        category = 'food',
        icon = '🥨',
        description = 'Scaduto da mesi, ma ancora commestibile.',
        effects = { hunger = 16, thirst = -3 }
    },
    ['empty_bottle'] = {
        name = 'empty_bottle',
        label = 'Bottiglia Vuota',
        weight = 60,
        stack = true,
        close = false,
        category = 'material',
        icon = '🍾',
        description = 'Può essere riempita d\'acqua o riciclata per plastica.'
    },
    ['empty_can'] = {
        name = 'empty_can',
        label = 'Barattolo di Latta Vuoto',
        weight = 55,
        stack = true,
        close = false,
        category = 'material',
        icon = '🥫',
        description = 'Latta leggera utile per allarmi sonori o fusione in rottami.'
    },
    ['rotten_trash'] = {
        name = 'rotten_trash',
        label = 'Scarti Inutilizzabili',
        weight = 150,
        stack = true,
        close = false,
        category = 'material',
        icon = '🗑️',
        description = 'Spazzatura varia senza grande valore, scomponibile al banco.'
    },
    ['animal_pelt'] = {
        name = 'animal_pelt',
        label = 'Pelle Animale Grezza',
        weight = 650,
        stack = true,
        close = false,
        category = 'material',
        icon = '🦌',
        description = 'Cuoio naturale ricavato scuoiando la fauna selvatica. Molto richiesto dai mercanti degli Avamposti.'
    },
    ['crop_seeds'] = {
        name = 'crop_seeds',
        label = 'Semi Selezionati da Orto',
        weight = 80,
        stack = true,
        close = true,
        category = 'material',
        icon = '🌱',
        description = 'Usali all\'interno del tuo territorio base per piantare un orto di sopravvivenza.'
    },
    ['fishing_rod'] = {
        name = 'fishing_rod',
        label = 'Canna da Pesca Artigianale',
        weight = 1100,
        stack = false,
        close = true,
        category = 'gear',
        icon = '🎣',
        degrade = 2,
        description = 'Usala vicino a fiumi, laghi o coste marine per procurarti pesce fresco.'
    },

    -- ========================
    -- COSTRUZIONE & BASI (arcane_building)
    -- ========================
    ['plot_totem'] = {
        name = 'plot_totem',
        label = 'Armadio del Territorio',
        weight = 8000,
        stack = false,
        close = true,
        category = 'gear',
        icon = '🏕️',
        description = 'Piazzalo per rivendicare un territorio su cui costruire. Il territorio può essere ampliato.'
    },
    ['building_plan'] = {
        name = 'building_plan',
        label = 'Progetto di Costruzione',
        weight = 150,
        stack = false,
        close = true,
        category = 'gear',
        icon = '📐',
        description = 'Apre il menu di costruzione. Necessario per edificare strutture nel tuo territorio.'
    },
    ['repair_hammer'] = {
        name = 'repair_hammer',
        label = 'Martello da Carpentiere',
        weight = 900,
        stack = false,
        close = true,
        category = 'gear',
        icon = '🔨',
        description = 'Serve a riparare e rinforzare le strutture della base.'
    },
    ['breach_charge'] = {
        name = 'breach_charge',
        label = 'Carica da Breccia',
        weight = 1800,
        stack = true,
        close = true,
        category = 'gear',
        icon = '💣',
        description = 'Esplosivo artigianale a tempo per abbattere strutture nemiche.'
    },
    ['cement_bag'] = {
        name = 'cement_bag',
        label = 'Sacco di Cemento',
        weight = 5000,
        stack = true,
        close = false,
        category = 'material',
        icon = '🧱',
        description = 'Indispensabile per blindare le strutture della base.'
    },

    -- ========================
    -- ARMI E MUNIZIONI (CON MODELLI 3D A VISTA IN FONDINA / DIETRO LE SPALLE)
    -- ========================
    ['WEAPON_KNIFE'] = {
        name = 'WEAPON_KNIFE',
        label = 'Coltello da Sopravvivenza',
        weight = 650,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'belt_left',
        visualModel = 'w_me_knife_01',
        category = 'weapon',
        icon = '🔪',
        degrade = 1,
        description = 'Lama affidabile per difesa ravvicinata. Visibile nel fodero alla cintura.'
    },
    ['WEAPON_BAT'] = {
        name = 'WEAPON_BAT',
        label = 'Mazza da Baseball',
        weight = 1300,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'back_secondary',
        visualModel = 'w_me_bat',
        category = 'weapon',
        icon = '🏏',
        degrade = 1,
        description = 'Arma contundente silenziosa. Portata dietro le spalle.'
    },
    ['WEAPON_FLASHLIGHT'] = {
        name = 'WEAPON_FLASHLIGHT',
        label = 'Torcia Tattica',
        weight = 450,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'belt_front',
        visualModel = 'w_me_flashlight',
        category = 'weapon',
        icon = '🔦',
        description = 'Indispensabile di notte. Agganciata alla cintura.'
    },
    ['WEAPON_PISTOL'] = {
        name = 'WEAPON_PISTOL',
        label = 'Pistola 9mm',
        weight = 1600,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'holster_hip',
        visualModel = 'w_pi_pistol',
        ammoItem = 'ammo_9mm',
        category = 'weapon',
        icon = '🔫',
        degrade = 2,
        description = 'Pistola semiautomatica 9mm. Visibile nella fondina sul fianco.'
    },
    ['WEAPON_PUMPSHOTGUN'] = {
        name = 'WEAPON_PUMPSHOTGUN',
        label = 'Fucile a Pompa Cal. 12',
        weight = 3600,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'back_primary',
        visualModel = 'w_sg_pumpshotgun',
        ammoItem = 'ammo_12g',
        category = 'weapon',
        icon = '💥',
        degrade = 2,
        description = 'Devastante a distanza ravvicinata. Portato a tracolla dietro le spalle.'
    },
    ['WEAPON_CARBINERIFLE'] = {
        name = 'WEAPON_CARBINERIFLE',
        label = 'Carabina d\'Assalto 5.56',
        weight = 4200,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'back_primary',
        visualModel = 'w_ar_carbinerifle',
        ammoItem = 'ammo_556',
        category = 'weapon',
        icon = '🎯',
        degrade = 2,
        description = 'Fucile militare 5.56. Portato a tracolla dietro le spalle.'
    },
    ['WEAPON_ASSAULTRIFLE'] = {
        name = 'WEAPON_ASSAULTRIFLE',
        label = 'Fucile d\'Assalto AK',
        weight = 4300,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'back_primary',
        visualModel = 'w_ar_assaultrifle',
        ammoItem = 'ammo_556',
        category = 'weapon',
        icon = '🎯',
        degrade = 2,
        description = 'Fucile d\'assalto robusto usato da predoni e milizie.'
    },
    ['WEAPON_COMBATPISTOL'] = {
        name = 'WEAPON_COMBATPISTOL',
        label = 'Pistola Tattica 9mm',
        weight = 1550,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'holster_hip',
        visualModel = 'w_pi_combatpistol',
        ammoItem = 'ammo_9mm',
        category = 'weapon',
        icon = '🔫',
        degrade = 2,
        description = 'Pistola d\'ordinanza ad alta affidabilità. Visibile in fondina.'
    },
    ['WEAPON_SNSPISTOL'] = {
        name = 'WEAPON_SNSPISTOL',
        label = 'Pistola Compatta',
        weight = 1100,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'holster_hip',
        visualModel = 'w_pi_sns_pistol',
        ammoItem = 'ammo_9mm',
        category = 'weapon',
        icon = '🔫',
        degrade = 2,
        description = 'Piccola pistola tascabile molto diffusa tra predoni e sopravvissuti.'
    },
    ['WEAPON_REVOLVER'] = {
        name = 'WEAPON_REVOLVER',
        label = 'Revolver Pesante',
        weight = 2100,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'holster_hip',
        visualModel = 'w_pi_revolver',
        ammoItem = 'ammo_9mm',
        category = 'weapon',
        icon = '🔫',
        degrade = 2,
        description = 'Tamburo ad alto potere d\'arresto.'
    },
    ['WEAPON_MICROSMG'] = {
        name = 'WEAPON_MICROSMG',
        label = 'Micro Mitra Automatico',
        weight = 2400,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'holster_hip',
        visualModel = 'w_sb_microsmg',
        ammoItem = 'ammo_9mm',
        category = 'weapon',
        icon = '🔫',
        degrade = 2,
        description = 'Mitra compatto ad altissima cadenza di fuoco.'
    },
    ['WEAPON_SMG'] = {
        name = 'WEAPON_SMG',
        label = 'Mitra Tattico 9mm',
        weight = 3100,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'back_primary',
        visualModel = 'w_sb_smg',
        ammoItem = 'ammo_9mm',
        category = 'weapon',
        icon = '🔫',
        degrade = 2,
        description = 'Mitra automatico portato a tracolla dietro le spalle.'
    },
    ['WEAPON_SAWNOFFSHOTGUN'] = {
        name = 'WEAPON_SAWNOFFSHOTGUN',
        label = 'Fucile a Canne Mozze',
        weight = 2700,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'back_secondary',
        visualModel = 'w_sg_sawnoff',
        ammoItem = 'ammo_12g',
        category = 'weapon',
        icon = '💥',
        degrade = 2,
        description = 'Doppietta accorciata letale negli scontri ravvicinati.'
    },
    ['WEAPON_CROWBAR'] = {
        name = 'WEAPON_CROWBAR',
        label = 'Piede di Porco',
        weight = 1400,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'belt_left',
        visualModel = 'w_me_crowbar',
        category = 'weapon',
        icon = '🔧',
        degrade = 1,
        description = 'Ottimo sia per spaccare crani di infetti che per forzare casse.'
    },
    ['WEAPON_MACHETE'] = {
        name = 'WEAPON_MACHETE',
        label = 'Machete da Sopravvivenza',
        weight = 1150,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'belt_left',
        visualModel = 'w_me_machette_lr',
        category = 'weapon',
        icon = '🗡️',
        degrade = 1,
        description = 'Lama pesante micidiale nel corpo a corpo.'
    },
    ['WEAPON_HATCHET'] = {
        name = 'WEAPON_HATCHET',
        label = 'Accetta da Campo',
        weight = 1350,
        stack = false,
        close = true,
        weapon = true,
        visualSlot = 'belt_left',
        visualModel = 'w_me_hatchet',
        category = 'weapon',
        icon = '🪓',
        degrade = 1,
        description = 'Utile per legna e combattimento ravvicinato.'
    },
    ['ammo_9mm'] = {
        name = 'ammo_9mm',
        label = 'Munizioni 9mm',
        weight = 18,
        stack = true,
        close = false,
        category = 'ammo',
        icon = '🔸',
        ammoWeaponClass = 'pistol',
        description = 'Proiettili calibro 9mm.'
    },
    ['ammo_12g'] = {
        name = 'ammo_12g',
        label = 'Cartucce Calibro 12',
        weight = 35,
        stack = true,
        close = false,
        category = 'ammo',
        icon = '🟥',
        ammoWeaponClass = 'shotgun',
        description = 'Cartucce a pallettoni per fucili a pompa.'
    },
    ['ammo_556'] = {
        name = 'ammo_556',
        label = 'Munizioni 5.56 NATO',
        weight = 25,
        stack = true,
        close = false,
        category = 'ammo',
        icon = '🟨',
        ammoWeaponClass = 'rifle',
        description = 'Proiettili per carabine d\'assalto.'
    },
    ['city_map'] = {
        name = 'city_map',
        label = 'Cartina della Città',
        weight = 80,
        stack = false,
        close = false,
        category = 'gear',
        equipSlot = 'map',
        icon = '🗺️',
        description = 'Mappa stradale pieghevole di San Andreas. Equipaggiala nello slot Mappa (o tienila nello zaino) per sbloccare la minimappa.'
    },
    ['radio'] = {
        name = 'radio',
        label = 'Radio Ricetrasmittente',
        weight = 350,
        stack = false,
        close = false,
        category = 'gear',
        equipSlot = 'radio',
        icon = '📻',
        description = 'Sintonizzatore VHF/FM portatile. Equipaggiala nello slot Radio e premi [J] per ascoltare Radio Sopravvivenza 104.7 FM e intercettare SOS militari.'
    },
    ['bio_sample'] = {
        name = 'bio_sample',
        label = 'Campione Mutagene Infetto',
        weight = 140,
        stack = true,
        close = false,
        category = 'material',
        icon = '🧬',
        description = 'Tessuto biologico mutato estratto da un Infetto Speciale. Molto ricercato da Medici e Mercanti.'
    },
    ['raider_dogtag'] = {
        name = 'raider_dogtag',
        label = 'Piastrina dei Predoni',
        weight = 50,
        stack = true,
        close = false,
        category = 'material',
        icon = '🏷️',
        description = 'Piastrina incisa strappata a un Predone abbattuto. Riscattabile presso Mercanti e Guardiani per Rottami.'
    },

    -- ========================
    -- ACCESSORI PERSONALIZZAZIONE ARMI 3D
    -- ========================
    ['att_suppressor'] = {
        name = 'att_suppressor',
        label = 'Silenziatore Tattico',
        weight = 320,
        stack = true,
        close = false,
        category = 'attachment',
        attachSlot = 'muzzle',
        icon = '🔇',
        description = 'Soppressore acustico universale. Montalo dall\'ispezione 3D dell\'arma (Tasto Destro ➔ Personalizza Arma) per silenziare gli spari.'
    },
    ['att_extclip'] = {
        name = 'att_extclip',
        label = 'Caricatore Esteso',
        weight = 280,
        stack = true,
        close = false,
        category = 'attachment',
        attachSlot = 'clip',
        icon = '🔋',
        description = 'Caricatore maggiorato ad alta capacità per pistole, mitra e fucili d\'assalto. Montabile dal menu Personalizza Arma 3D.'
    },
    ['att_grip'] = {
        name = 'att_grip',
        label = 'Impugnatura Verticale Grip',
        weight = 220,
        stack = true,
        close = false,
        category = 'attachment',
        attachSlot = 'grip',
        icon = '✊',
        description = 'Impugnatura sottocanna ergonomica per fucili d\'assalto e carabine: migliora stabilità e controllo del rinculo.'
    },
    ['att_scope'] = {
        name = 'att_scope',
        label = 'Mirino Ottico Tattico',
        weight = 300,
        stack = true,
        close = false,
        category = 'attachment',
        attachSlot = 'scope',
        icon = '🔭',
        description = 'Ottica di precisione / olografica per mitra e fucili d\'assalto. Migliora lo zoom e l\'acquisizione del bersaglio.'
    },
    ['att_flashlight'] = {
        name = 'att_flashlight',
        label = 'Torcia Tattica Sub-Canna',
        weight = 190,
        stack = true,
        close = false,
        category = 'attachment',
        attachSlot = 'flashlight',
        icon = '🔦',
        description = 'Modulo luminoso per slitta arma: illumina il bersaglio mirando al buio.'
    },

    -- ========================
    -- BORSELLI & GIBERNE PORTAMUNIZIONI (STASH EQUIPAGGIABILE DEDICATO ALLE MUNIZIONI)
    -- ========================
    ['ammo_pouch_small'] = {
        name = 'ammo_pouch_small',
        label = 'Borsello Portamunizioni',
        weight = 350,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'ammo',
        ammoStash = { slots = 6, maxWeight = 6000 },
        icon = '🧨',
        description = 'Borsello in tela rinforzata da cinturone (6 slot / 6.0 kg). Accetta solo munizioni: l\'arma pesca e ricarica i colpi direttamente da qui.'
    },
    ['ammo_pouch_military'] = {
        name = 'ammo_pouch_military',
        label = 'Giberna Tattica Militare',
        weight = 550,
        stack = false,
        close = false,
        category = 'clothing',
        equipSlot = 'ammo',
        ammoStash = { slots = 10, maxWeight = 12000 },
        icon = '🧨',
        description = 'Giberna modulare militare ad alta capacità (10 slot / 12.0 kg). Custodisce solo munizioni e alimenta direttamente le armi impugnate.'
    },

    -- ========================
    -- TOKEN VIRTUALI VALUTE DI CONTENITORE (AUTO-CONVERTITI NELL'ACCOUNT IN ALTO ALLA RACCOLTA)
    -- ========================
    ['__currency_cash'] = {
        name = '__currency_cash',
        label = 'Mazzetta di Contanti',
        weight = 0,
        stack = true,
        close = false,
        category = 'misc',
        isCurrencyToken = true,
        currencyAccount = 'cash',
        icon = '💵',
        description = 'Banconote in contanti. Raccogliendole vengono accreditate istantaneamente nel tuo portafoglio in alto senza occupare slot.'
    },
    ['__currency_dirty'] = {
        name = '__currency_dirty',
        label = 'Mazzetta di Soldi Sporchi',
        weight = 0,
        stack = true,
        close = false,
        category = 'misc',
        isCurrencyToken = true,
        currencyAccount = 'dirty_money',
        icon = '🩸',
        description = 'Denaro non tracciato. Raccogliendolo viene accreditato istantaneamente nel tuo saldo Soldi Sporchi senza occupare slot.'
    },
    ['__currency_scrap'] = {
        name = '__currency_scrap',
        label = 'Sacchetto di Rottami Valuta',
        weight = 0,
        stack = true,
        close = false,
        category = 'misc',
        isCurrencyToken = true,
        currencyAccount = 'scrap',
        icon = '🔩',
        description = 'Rottami di scambio. Raccogliendoli vengono accreditati istantaneamente nel tuo contatore Rottami in alto senza occupare slot.'
    },
}

function GetItemDefinition(itemName)
    if not itemName then return nil end
    return ArcaneItems[itemName] or ArcaneItems[string.lower(itemName)] or ArcaneItems[string.upper(itemName)]
end

exports('GetItemDefinition', GetItemDefinition)
exports('GetItems', function() return ArcaneItems end)
