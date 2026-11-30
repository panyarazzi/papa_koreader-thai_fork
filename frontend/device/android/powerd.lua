local BasePowerD = require("device/generic/powerd")
local _, android = pcall(require, "android")

local AndroidPowerD = BasePowerD:new{
    fl_min = 0,
    fl_max = 100,
}

function AndroidPowerD:frontlightIntensityHW()
    if self.use_device_frontlight then
        return self.fl_min
    end
    return math.floor(android.getScreenBrightness() / self.bright_diff * self.fl_max)
end

function AndroidPowerD:setIntensityHW(intensity)
    if self.use_device_frontlight then return end
    -- If the frontlight switch was off, turn it on.
    android.enableFrontlightSwitch()

    self.fl_intensity = intensity
    android.setScreenBrightness(math.floor(intensity * self.bright_diff / self.fl_max))
    self:_decideFrontlightState()
end

function AndroidPowerD:init(skip_warmth_restore)
    self.use_device_frontlight = G_reader_settings:isTrue("android_use_device_frontlight")
    if self.use_device_frontlight then
        -- In device-owned mode, do not even query Android's light state or ranges.
        -- The physical device/firmware remains the sole owner of brightness and warmth.
        self.fl_warmth_min = 0
        self.fl_warmth_max = 100
        self.warm_diff = 100
        self.fl_warmth = G_reader_settings:readSetting("frontlight_warmth") or 0
        return
    end

    local min_bright = android.getScreenMinBrightness()
    self.bright_diff = android.getScreenMaxBrightness() - min_bright

    -- if necessary scale fl_min:
    --    do not use fl_min==0 if getScreenMinBrightness!=0,
    --    because intenstiy==0 would mean to use system intensity
    if min_bright ~= self.fl_min then
        self.fl_min = math.ceil(min_bright * self.fl_max / self.bright_diff)
    end

    if self.device:hasNaturalLight() then
        self.fl_warmth_min = android.getScreenMinWarmth()
        self.fl_warmth_max = android.getScreenMaxWarmth()
        self.warm_diff = self.fl_warmth_max - self.fl_warmth_min

        -- BasePowerD only sets warmth_scale after init() returns, c.f. KoboPowerD:init.
        self.warmth_scale = 100 / self.fl_warmth_max

        local warmth = G_reader_settings:readSetting("frontlight_warmth")
        if skip_warmth_restore then
            -- Switching ownership must adopt the current device value, not restore
            -- an older KOReader value and unexpectedly change the light.
            self.fl_warmth = self:frontlightWarmthHW()
        elseif warmth then
            self.fl_warmth = warmth
            self:setWarmth(warmth, true)
        end
    end
end

function AndroidPowerD:setWarmthHW(warmth)
    if self.use_device_frontlight then return end
    android.setScreenWarmth(warmth)
end

function AndroidPowerD:frontlightWarmthHW()
    if self.use_device_frontlight then
        return G_reader_settings:readSetting("frontlight_warmth") or 0
    end
    return android.getScreenWarmth() * self.warm_diff
end

-- Block every public KOReader control path while the device owns its light.
-- Hardware buttons and firmware remain free to change the physical light state.
function AndroidPowerD:setIntensity(intensity, no_broadcast)
    if self.use_device_frontlight then return false end
    return BasePowerD.setIntensity(self, intensity, no_broadcast)
end

function AndroidPowerD:setWarmth(warmth, force_setting)
    if self.use_device_frontlight then return false end
    return BasePowerD.setWarmth(self, warmth, force_setting)
end

function AndroidPowerD:turnOnFrontlight(done_callback)
    if self.use_device_frontlight then return false end
    return BasePowerD.turnOnFrontlight(self, done_callback)
end

function AndroidPowerD:turnOffFrontlight(done_callback)
    if self.use_device_frontlight then return false end
    return BasePowerD.turnOffFrontlight(self, done_callback)
end

function AndroidPowerD:setDeviceFrontlightMode(enabled)
    enabled = not not enabled
    if enabled == self.use_device_frontlight then return false end

    if enabled then
        -- We are still in app-owned mode here. Explicitly release any residual
        -- app brightness override before handing control to the device. Do this
        -- even when KOReader's cached on/off state says the light is already off:
        -- the Android brightness scale can round a near-minimum value to "off"
        -- while the window still retains a faint non-zero brightness.
        -- -1 maps to Android BRIGHTNESS_OVERRIDE_NONE: release the Activity
        -- window override so firmware/system controls regain brightness ownership.
        android.setScreenBrightness(-1)
        if self.device:hasNaturalLight() and android.hasStandaloneWarmth() then
            android.setScreenWarmth(self.fl_warmth_min)
        end

        self.use_device_frontlight = true
        G_reader_settings:saveSetting("android_use_device_frontlight", true)
        self.fl_intensity = self.fl_min
        self.is_fl_on = false
        self.fl_was_on = false
    else
        -- Persist ownership first: init() reads this setting to decide whether
        -- it may query Android's current brightness/warmth ranges.
        G_reader_settings:saveSetting("android_use_device_frontlight", false)
        self.use_device_frontlight = false

        -- Re-acquire ownership by adopting the current hardware state only.
        -- init(true) reads current ranges but deliberately does not restore saved warmth.
        self:init(true)
        self.fl_intensity = self:frontlightIntensityHW()
        self:_decideFrontlightState()
        if self.device:hasNaturalLight() then
            self.fl_warmth = self:frontlightWarmthHW()
        end
        self:updateResumeFrontlightState()
    end

    self:stateChanged()
    return true
end

function AndroidPowerD:getCapacityHW()
    return android.getBatteryLevel()
end

function AndroidPowerD:isChargingHW()
    return android.isCharging()
end

function AndroidPowerD:turnOffFrontlightHW()
    if self.use_device_frontlight then return false end
    if not self:isFrontlightOnHW() then
        return
    end
    android.setScreenBrightness(self.fl_min)

    if android.hasStandaloneWarmth() then
        android.setScreenWarmth(self.fl_warmth_min)
    end
end

function AndroidPowerD:turnOnFrontlightHW(done_callback)
    if self.use_device_frontlight then return false end
    if self:isFrontlightOn() and self:isFrontlightOnHW() then
        return
    end
    -- on devices with a software frontlight switch (e.g Tolinos), enable it
    android.enableFrontlightSwitch()

    android.setScreenBrightness(math.floor(self.fl_intensity * self.bright_diff / self.fl_max))

    if android.hasStandaloneWarmth() then
        android.setScreenWarmth(math.floor(self.fl_warmth / self.warm_diff))
    end
    return false
end

return AndroidPowerD
