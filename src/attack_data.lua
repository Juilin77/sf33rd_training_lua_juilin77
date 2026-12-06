attack_data = {}

-- Shun Goku Satsu adds 14 hits to the combo counter on its damage frame. For some
-- defenders the game ends the combo within that same frame, so the counter already
-- reads 0 and the final count has to be rebuilt from the previous frame.
local sgs_ext_animations = { gouki = "ddd4", shingouki = "13e8" }
local sgs_extra_hits = 14

function attack_data_update(_attacker, _defender)
  attack_data.player_id = _attacker.id

  if _attacker.combo == nil then
    _attacker.combo = 0
  end

  local _combo = _attacker.combo
  local _previous_combo = attack_data.previous_combo
  local _previous_life = attack_data.previous_defender_life
  local _in_sgs = _attacker.animation ~= nil and _attacker.animation == sgs_ext_animations[_attacker.char_str]

  if _in_sgs and _combo == 0 and _previous_combo > 0
    and _previous_life ~= nil and _defender.life < _previous_life then
    _combo = math.min(_previous_combo + sgs_extra_hits, 99)
  end

  -- The grab itself adds 1 hit before any damage. Leave the displayed count untouched until
  -- the damage frame, so the final count overwrites the previous one directly.
  if not _in_sgs or _attacker.combo ~= attack_data.sgs_grab_combo then
    attack_data.sgs_grab_combo = nil
    if _in_sgs and _attacker.combo > _previous_combo and _defender.life == _previous_life then
      attack_data.sgs_grab_combo = _attacker.combo
    end
  end
  local _grab_pending = attack_data.sgs_grab_combo ~= nil

  attack_data.previous_combo = _attacker.combo
  attack_data.previous_defender_life = _defender.life

  if _combo == 0 then
    attack_data.last_hit_combo = 0
  end

  if _attacker.damage_of_next_hit ~= 0 then
    attack_data.damage = _attacker.damage_of_next_hit
    attack_data.stun = _attacker.stun_of_next_hit

    if _combo > attack_data.last_hit_combo and attack_data.last_hit_combo ~= 0 then
      attack_data.total_damage = attack_data.total_damage + _attacker.damage_of_next_hit
      attack_data.total_stun = attack_data.total_stun + _attacker.stun_of_next_hit
    elseif _combo == attack_data.last_hit_combo then
      -- Repeated hit, skip
    else
      attack_data.total_damage = _attacker.damage_of_next_hit
      attack_data.total_stun = _attacker.stun_of_next_hit
    end

    attack_data.last_hit_combo = _combo
  end

  if not _grab_pending then
    if _combo ~= 0 then
      attack_data.combo = _combo
    end
    if _combo > attack_data.max_combo then
      attack_data.max_combo = _combo
    end
  end
end

function attack_data_display()
  local _text_width1 = get_text_width("Damage: ")
  local _text_width2 = get_text_width("Stun: ")
  local _text_width3 = get_text_width("Combo: ")
  local _text_width4 = get_text_width("Total Damage: ")
  local _text_width5 = get_text_width("Total Stun: ")
  local _text_width6 = get_text_width("Max Combo: ")

  local _x1 = 0
  local _x2 = 0
  local _x3 = 0
  local _x4 = 0
  local _x5 = 0
  local _x6 = 0
  local _y = 49

  local _x_spacing = 80

  if attack_data.player_id == 1 then
    local _base = screen_width - 138
    _x1 = _base - _text_width1
    _x2 = _base - _text_width2
    _x3 = _base - _text_width3
    local _base2 = _base + _x_spacing
    _x4 = _base2 - _text_width4
    _x5 = _base2 - _text_width5
    _x6 = _base2 - _text_width6
  elseif attack_data.player_id == 2 then
    local _base = 82
    _x1 = _base - _text_width1
    _x2 = _base - _text_width2
    _x3 = _base - _text_width3
    local _base2 = _base + _x_spacing
    _x4 = _base2 - _text_width4
    _x5 = _base2 - _text_width5
    _x6 = _base2 - _text_width6
  end

  gui.text(_x1, _y, string.format("Damage: "))
  gui.text(_x1 + _text_width1, _y, string.format("%d", attack_data.damage))

  gui.text(_x2, _y + 10, string.format("Stun: "))
  gui.text(_x2 + _text_width2, _y + 10, string.format("%d", attack_data.stun))

  gui.text(_x3, _y + 20, string.format("Combo: "))
  gui.text(_x3 + _text_width3, _y + 20, string.format("%d", attack_data.combo))

  gui.text(_x4, _y, string.format("Total Damage: "))
  gui.text(_x4 + _text_width4, _y, string.format("%d", attack_data.total_damage))

  gui.text(_x5, _y + 10, string.format("Total Stun: "))
  gui.text(_x5 + _text_width5, _y + 10, string.format("%d", attack_data.total_stun))

  gui.text(_x6, _y + 20, string.format("Max Combo: "))
  gui.text(_x6 + _text_width6, _y + 20, string.format("%d", attack_data.max_combo))
end

function attack_data_reset()
  attack_data = {
    player_id = nil,
    last_hit_combo = 0,

    damage = 0,
    stun = 0,
    combo = 0,
    total_damage = 0,
    total_stun = 0,
    max_combo = 0,

    previous_combo = 0,
    previous_defender_life = nil,
    sgs_grab_combo = nil,
  }
end
attack_data_reset()