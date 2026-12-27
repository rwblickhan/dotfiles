-- Densities for calculator.lua, so masses and volumes of an ingredient or
-- material convert to each other. Powders assume they're spooned, not packed.

local M = {}

local cup = 236.5882365

local gramsPerCup = {
  { "all purpose flour", 120, "flour,plain flour,ap flour,white flour" },
  { "bread flour", 120 },
  { "cake flour", 120 },
  { "self rising flour", 113, "self raising flour" },
  { "whole wheat flour", 113, "wheat flour,wholemeal flour" },
  { "pastry flour", 106 },
  { "rye flour", 106 },
  { "almond flour", 96, "almond meal,ground almonds" },
  { "coconut flour", 128 },
  { "oat flour", 92 },
  { "rice flour", 142 },
  { "tapioca flour", 113, "tapioca starch" },
  { "semolina", 163, "semolina flour" },
  { "cornmeal", 138, "polenta" },
  { "cornstarch", 112, "corn starch,cornflour" },
  { "sugar", 198, "granulated sugar,white sugar,caster sugar" },
  { "brown sugar", 213, "light brown sugar,dark brown sugar" },
  { "powdered sugar", 113, "icing sugar,confectioners sugar" },
  { "honey", 336 },
  { "maple syrup", 312 },
  { "corn syrup", 312 },
  { "golden syrup", 336 },
  { "agave", 336, "agave syrup,agave nectar" },
  { "molasses", 340, "treacle" },
  { "butter", 226.8, "margarine" },
  { "shortening", 184 },
  { "vegetable oil", 218, "oil,canola oil,sunflower oil,cooking oil" },
  { "olive oil", 216 },
  { "coconut oil", 218 },
  { "milk", 244, "whole milk,skim milk" },
  { "buttermilk", 245 },
  { "heavy cream", 238, "cream,whipping cream,double cream" },
  { "half and half", 242 },
  { "sour cream", 230 },
  { "yogurt", 245, "yoghurt,greek yogurt" },
  { "condensed milk", 306, "sweetened condensed milk" },
  { "evaporated milk", 252 },
  { "coconut milk", 240 },
  { "cream cheese", 227 },
  { "ricotta", 246 },
  { "cheddar", 113, "shredded cheese,grated cheese" },
  { "parmesan", 100 },
  { "cocoa", 84, "cocoa powder" },
  { "chocolate chips", 170 },
  { "table salt", 288, "salt,sea salt,fine salt" },
  { "diamond crystal kosher salt", 128, "kosher salt,diamond kosher salt" },
  { "morton kosher salt", 240 },
  { "baking soda", 288, "bicarbonate of soda" },
  { "baking powder", 192 },
  { "yeast", 149, "instant yeast,active dry yeast" },
  { "cinnamon", 125 },
  { "vanilla extract", 208, "vanilla" },
  { "oats", 89, "rolled oats,oatmeal" },
  { "rice", 185, "white rice,uncooked rice" },
  { "quinoa", 170 },
  { "lentils", 192 },
  { "chickpeas", 200 },
  { "black beans", 194 },
  { "breadcrumbs", 112 },
  { "panko", 50 },
  { "walnuts", 113 },
  { "pecans", 113 },
  { "almonds", 142 },
  { "raisins", 149 },
  { "peanut butter", 270 },
  { "jam", 320, "jelly" },
  { "applesauce", 244 },
  { "pumpkin puree", 245 },
  { "tomato sauce", 245 },
  { "ketchup", 272 },
  { "mayonnaise", 220, "mayo" },
  { "soy sauce", 255 },
  { "vinegar", 239 },
  { "lemon juice", 244, "lime juice" },
}

local gramsPerMilliliter = {
  { "water", 1 }, { "ice", 0.917 }, { "ethanol", 0.789 }, { "gasoline", 0.745, "petrol" }, { "diesel", 0.832 },
  { "sand", 1.6 }, { "concrete", 2.4 }, { "aluminum", 2.7, "aluminium" }, { "iron", 7.874 }, { "steel", 7.85 },
  { "copper", 8.96 }, { "silver", 10.49 }, { "lead", 11.34 }, { "mercury", 13.534 }, { "gold", 19.32 },
  { "platinum", 21.45 },
}

local byName = {}

local function define(entry, density, note)
  local substance = { name = entry[1], factor = density * 1000, note = note }
  byName[entry[1]] = substance
  for name in (entry[3] or ""):gmatch("[^,]+") do byName[name] = substance end
end

for _, entry in ipairs(gramsPerCup) do
  define(entry, entry[2] / cup, string.format("%s at %g g/cup", entry[1], entry[2]))
end
for _, entry in ipairs(gramsPerMilliliter) do
  define(entry, entry[2], string.format("%s at %g g/mL", entry[1], entry[2]))
end

M.modifiers = {}
for word in ("packed melted softened chopped sifted cold warm hot fresh dried dry organic salted unsalted ground grated shredded raw uncooked"):gmatch("%a+") do
  M.modifiers[word] = true
end

function M.lookup(name)
  name = name:lower()
  return byName[name] or byName[name .. "s"] or byName[name:gsub("s$", "")]
end

return M
