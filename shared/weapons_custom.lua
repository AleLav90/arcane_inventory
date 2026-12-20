WeaponCustomConfig = {}

-- Ordine e metadati slot accessori arma
WeaponCustomConfig.AttachmentSlots = {
    { id = 'muzzle',     item = 'att_suppressor', label = 'Volata / Silenziatore', icon = '🔇' },
    { id = 'clip',       item = 'att_extclip',    label = 'Caricatore Esteso',     icon = '🔋' },
    { id = 'grip',       item = 'att_grip',       label = 'Impugnatura (Grip)',    icon = '✊' },
    { id = 'scope',      item = 'att_scope',      label = 'Ottica / Mirino',       icon = '🔭' },
    { id = 'flashlight', item = 'att_flashlight', label = 'Torcia Sub-Canna',      icon = '🔦' },
}

WeaponCustomConfig.ItemToSlot = {
    ['att_suppressor'] = 'muzzle',
    ['att_extclip']    = 'clip',
    ['att_grip']       = 'grip',
    ['att_scope']      = 'scope',
    ['att_flashlight'] = 'flashlight',
}

-- Mappatura componenti nativi GTA V per ciascuna arma compatibile
WeaponCustomConfig.WeaponAttachments = {
    ['WEAPON_PISTOL'] = {
        muzzle     = 'COMPONENT_AT_PI_SUPP_02',
        clip       = 'COMPONENT_PISTOL_CLIP_02',
        flashlight = 'COMPONENT_AT_PI_FLSH',
    },
    ['WEAPON_COMBATPISTOL'] = {
        muzzle     = 'COMPONENT_AT_PI_SUPP',
        clip       = 'COMPONENT_COMBATPISTOL_CLIP_02',
        flashlight = 'COMPONENT_AT_PI_FLSH',
    },
    ['WEAPON_SNSPISTOL'] = {
        clip       = 'COMPONENT_SNSPISTOL_CLIP_02',
    },
    ['WEAPON_MICROSMG'] = {
        muzzle     = 'COMPONENT_AT_AR_SUPP_02',
        clip       = 'COMPONENT_MICROSMG_CLIP_02',
        scope      = 'COMPONENT_AT_SCOPE_MACRO',
        flashlight = 'COMPONENT_AT_PI_FLSH',
    },
    ['WEAPON_SMG'] = {
        muzzle     = 'COMPONENT_AT_PI_SUPP',
        clip       = 'COMPONENT_SMG_CLIP_02',
        scope      = 'COMPONENT_AT_SCOPE_MACRO_02',
        flashlight = 'COMPONENT_AT_AR_FLSH',
    },
    ['WEAPON_PUMPSHOTGUN'] = {
        muzzle     = 'COMPONENT_AT_SR_SUPP',
        flashlight = 'COMPONENT_AT_AR_FLSH',
    },
    ['WEAPON_CARBINERIFLE'] = {
        muzzle     = 'COMPONENT_AT_AR_SUPP',
        clip       = 'COMPONENT_CARBINERIFLE_CLIP_02',
        grip       = 'COMPONENT_AT_AR_AFGRIP',
        scope      = 'COMPONENT_AT_SCOPE_MEDIUM',
        flashlight = 'COMPONENT_AT_AR_FLSH',
    },
    ['WEAPON_ASSAULTRIFLE'] = {
        muzzle     = 'COMPONENT_AT_AR_SUPP_02',
        clip       = 'COMPONENT_ASSAULTRIFLE_CLIP_02',
        grip       = 'COMPONENT_AT_AR_AFGRIP',
        scope      = 'COMPONENT_AT_SCOPE_MACRO',
        flashlight = 'COMPONENT_AT_AR_FLSH',
    },
}

-- =========================================================
-- RICETTE SCOMPOSIZIONE (SOLO ARMI, VESTITI E PARTI D'AUTO)
-- =========================================================
WeaponCustomConfig.DismantleRecipes = {
    -- 1. ARMI BIANCHE & TATTICHE
    ['WEAPON_KNIFE']          = { { item = 'scrap_metal', count = 2 }, { item = 'plastic_scrap', count = 1 } },
    ['WEAPON_MACHETE']        = { { item = 'scrap_metal', count = 3 }, { item = 'wood', count = 1 } },
    ['WEAPON_HATCHET']        = { { item = 'scrap_metal', count = 2 }, { item = 'wood', count = 2 } },
    ['WEAPON_CROWBAR']        = { { item = 'scrap_metal', count = 3 } },
    ['WEAPON_BAT']            = { { item = 'wood', count = 3 } },
    ['WEAPON_FLASHLIGHT']     = { { item = 'plastic_scrap', count = 2 }, { item = 'electronics', count = 1 } },

    -- 2. ARMI DA FUOCO
    ['WEAPON_SNSPISTOL']      = { { item = 'scrap_metal', count = 2 }, { item = 'plastic_scrap', count = 1 }, { item = 'gunpowder', count = 1 } },
    ['WEAPON_PISTOL']         = { { item = 'scrap_metal', count = 3 }, { item = 'plastic_scrap', count = 1 }, { item = 'gunpowder', count = 1 } },
    ['WEAPON_COMBATPISTOL']   = { { item = 'scrap_metal', count = 3 }, { item = 'plastic_scrap', count = 2 }, { item = 'gunpowder', count = 1 } },
    ['WEAPON_REVOLVER']       = { { item = 'scrap_metal', count = 4 }, { item = 'wood', count = 1 }, { item = 'gunpowder', count = 1 } },
    ['WEAPON_MICROSMG']       = { { item = 'scrap_metal', count = 3 }, { item = 'plastic_scrap', count = 2 }, { item = 'gunpowder', count = 2 } },
    ['WEAPON_SMG']            = { { item = 'scrap_metal', count = 4 }, { item = 'plastic_scrap', count = 2 }, { item = 'gunpowder', count = 2 } },
    ['WEAPON_SAWNOFFSHOTGUN'] = { { item = 'scrap_metal', count = 3 }, { item = 'wood', count = 2 }, { item = 'gunpowder', count = 1 } },
    ['WEAPON_PUMPSHOTGUN']    = { { item = 'scrap_metal', count = 4 }, { item = 'plastic_scrap', count = 2 }, { item = 'gunpowder', count = 2 } },
    ['WEAPON_CARBINERIFLE']   = { { item = 'scrap_metal', count = 5 }, { item = 'plastic_scrap', count = 2 }, { item = 'gunpowder', count = 2 } },
    ['WEAPON_ASSAULTRIFLE']   = { { item = 'scrap_metal', count = 5 }, { item = 'wood', count = 2 }, { item = 'gunpowder', count = 2 } },

    -- 3. VESTITI & ZAINI
    ['cap_survivor']          = { { item = 'cloth', count = 2 } },
    ['beanie_wool']           = { { item = 'cloth', count = 2 } },
    ['bandana_mask']          = { { item = 'cloth', count = 2 } },
    ['tshirt_survivor']       = { { item = 'cloth', count = 2 } },
    ['gloves_work']           = { { item = 'cloth', count = 2 } },
    ['sneakers_worn']         = { { item = 'cloth', count = 2 }, { item = 'plastic_scrap', count = 1 } },
    ['hoodie_survivor']       = { { item = 'cloth', count = 3 } },
    ['jeans_worn']            = { { item = 'cloth', count = 3 } },
    ['jacket_survivor']       = { { item = 'cloth', count = 4 }, { item = 'plastic_scrap', count = 1 } },
    ['gloves_tactical']       = { { item = 'cloth', count = 2 }, { item = 'plastic_scrap', count = 1 } },
    ['pants_cargo']           = { { item = 'cloth', count = 3 }, { item = 'plastic_scrap', count = 1 } },
    ['pants_military']        = { { item = 'cloth', count = 4 }, { item = 'duct_tape', count = 1 } },
    ['boots_trekking']        = { { item = 'cloth', count = 2 }, { item = 'rubber_hose', count = 1 } },
    ['boots_work']            = { { item = 'cloth', count = 2 }, { item = 'scrap_metal', count = 1 } },
    ['boots_combat']          = { { item = 'cloth', count = 2 }, { item = 'scrap_metal', count = 2 } },
    ['helmet_tactical']       = { { item = 'scrap_metal', count = 2 }, { item = 'plastic_scrap', count = 2 }, { item = 'cloth', count = 1 } },
    ['gas_mask']              = { { item = 'plastic_scrap', count = 2 }, { item = 'glass_shards', count = 1 }, { item = 'rubber_hose', count = 1 } },
    ['vest_tactical']         = { { item = 'cloth', count = 4 }, { item = 'scrap_metal', count = 3 } },
    ['backpack_small']        = { { item = 'cloth', count = 4 }, { item = 'plastic_scrap', count = 1 } },
    ['backpack_military']     = { { item = 'cloth', count = 5 }, { item = 'duct_tape', count = 1 }, { item = 'scrap_metal', count = 1 } },
    ['ammo_pouch_small']      = { { item = 'cloth', count = 3 }, { item = 'plastic_scrap', count = 1 } },
    ['ammo_pouch_military']   = { { item = 'cloth', count = 4 }, { item = 'duct_tape', count = 1 }, { item = 'scrap_metal', count = 1 } },

    -- 4. PARTI DI AUTO
    ['old_engine']            = { { item = 'scrap_metal', count = 5 }, { item = 'wires', count = 2 }, { item = 'rubber_hose', count = 1 } },
    ['car_battery']           = { { item = 'scrap_metal', count = 2 }, { item = 'electronics', count = 2 }, { item = 'plastic_scrap', count = 2 } },
    ['radiator_part']         = { { item = 'scrap_metal', count = 3 }, { item = 'rubber_hose', count = 1 } },
    ['vehicle_wheel']         = { { item = 'rubber_hose', count = 2 }, { item = 'scrap_metal', count = 2 } },
    ['spark_plugs']           = { { item = 'scrap_metal', count = 1 }, { item = 'electronics', count = 1 } },
}

function GetDismantleRecipe(itemName)
    if not itemName then return nil end
    local direct = WeaponCustomConfig.DismantleRecipes[itemName]
        or WeaponCustomConfig.DismantleRecipes[string.upper(itemName)]
        or WeaponCustomConfig.DismantleRecipes[string.lower(itemName)]
    if direct then return direct end

    local def = GetItemDefinition and GetItemDefinition(itemName) or nil
    if def then
        if def.weapon then
            return { { item = 'scrap_metal', count = 2 }, { item = 'plastic_scrap', count = 1 } }
        elseif def.category == 'clothing' then
            return { { item = 'cloth', count = 2 } }
        end
    end
    return nil
end

function GetWeaponSupportedAttachments(weaponName)
    if not weaponName then return nil end
    return WeaponCustomConfig.WeaponAttachments[weaponName]
        or WeaponCustomConfig.WeaponAttachments[string.upper(weaponName)]
end

-- =========================================================
-- MODELLI PROP 3D PER ISPEZIONE OGGETTI NON-ARMA
-- =========================================================
WeaponCustomConfig.InspectPropModels = {
    -- Bevande e cibo
    ['water']             = 'prop_ld_flow_bottle',
    ['dirty_water']       = 'prop_ld_flow_bottle',
    ['energy_drink']      = 'prop_energy_drink',
    ['hot_coffee']        = 'p_amb_coffeecup_01',
    ['half_soda']         = 'prop_ecola_can',
    ['canned_beans']      = 'prop_food_bs_coffee',
    ['cooked_meat']       = 'prop_cs_steak',
    ['mre_ration']        = 'prop_food_bag1',
    ['spoiled_food']      = 'prop_food_bag2',
    ['stale_snack']       = 'prop_ld_snack_01',

    -- Medicina
    ['bandage']           = 'prop_stat_pack_01',
    ['medkit']            = 'prop_ld_health_pack',
    ['antibiotics']       = 'prop_cs_pills',
    ['radaway']           = 'prop_ld_health_pack',
    ['adrenaline']        = 'prop_syringe_01',

    -- Abiti e zaini
    ['backpack_small']    = 'p_michael_backpack_s',
    ['backpack_military'] = 'p_ld_heist_bag_s',
    ['helmet_tactical']   = 'prop_hard_hat_01',
    ['cap_survivor']      = 'prop_cap_01',
    ['vest_tactical']     = 'prop_armour_pickup',
    ['gas_mask']          = 'p_s_scuba_mask_s',

    -- Parti d'auto e attrezzi
    ['old_engine']        = 'prop_car_engine_01',
    ['car_battery']       = 'prop_car_battery_01',
    ['spark_plugs']       = 'prop_tool_screwdvr01',
    ['radiator_part']     = 'prop_rad_waste_barrel_01',
    ['vehicle_wheel']     = 'prop_wheel_01',
    ['fuel_can']          = 'prop_jerrycan_01a',
    ['vehicle_key']       = 'p_car_keys_01',
    ['repair_kit']        = 'prop_tool_box_04',
    ['vehicle_blueprint'] = 'prop_cd_paper_pile1',

    -- Materiali, elettronica e building
    ['scrap_metal']       = 'prop_rub_scrap_02',
    ['cloth']             = 'prop_rag_01',
    ['wood']              = 'prop_fncwood_16e',
    ['electronics']       = 'prop_cs_server_drive',
    ['duct_tape']         = 'prop_gaffer_tape',
    ['plastic_scrap']     = 'prop_ld_rub_binbag_01',
    ['glass_shards']      = 'prop_sh_tall_glass',
    ['nails_box']         = 'prop_tool_box_01',
    ['wires']             = 'prop_elecbox_10',
    ['rubber_hose']       = 'prop_hose_2',
    ['gunpowder']         = 'prop_CoolingFan_01',
    ['lockpick']          = 'prop_tool_screwdvr02',
    ['city_map']          = 'prop_tourist_map_01',
    ['radio']             = 'prop_cs_walkie_talkie',
    ['plot_totem']        = 'prop_Mil_Crate_01',
    ['building_plan']     = 'prop_cd_paper_pile1',
    ['repair_hammer']     = 'prop_tool_hammer',
    ['breach_charge']     = 'prop_bomb_01',
    ['cement_bag']        = 'prop_cementbags01',
    ['ammo_9mm']          = 'prop_ld_ammo_pack_01',
    ['ammo_12g']          = 'prop_ld_ammo_pack_02',
    ['ammo_556']          = 'prop_ld_ammo_pack_03',

    -- Accessori armi
    ['att_suppressor']    = 'w_at_ar_supp',
    ['att_extclip']       = 'w_pi_pistol_mag2',
    ['att_grip']          = 'w_at_ar_afgrip',
    ['att_scope']         = 'w_at_scope_medium',
    ['att_flashlight']    = 'w_at_ar_flsh',
    ['ammo_pouch_small']    = 'prop_ld_ammo_pack_01',
    ['ammo_pouch_military'] = 'prop_ld_ammo_pack_03',
}
