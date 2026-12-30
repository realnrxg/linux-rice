.pragma library

const unitGroups = [
    [["m|meter|meters|metre|metres", "m", 1], ["km|kilometer|kilometers|kilometre|kilometres", "km", 1000],
        ["cm|centimeter|centimeters|centimetre|centimetres", "cm", 0.01], ["mm|millimeter|millimeters|millimetre|millimetres", "mm", 0.001],
        ["mi|mile|miles", "mi", 1609.344], ["yd|yard|yards", "yd", 0.9144], ["ft|foot|feet", "ft", 0.3048],
        ["in|inch|inches", "in", 0.0254]],
    [["kg|kilogram|kilograms", "kg", 1], ["g|gram|grams", "g", 0.001], ["mg|milligram|milligrams", "mg", 0.000001],
        ["lb|lbs|pound|pounds", "lb", 0.45359237], ["oz|ounce|ounces", "oz", 0.028349523125]],
    [["l|liter|liters|litre|litres", "L", 1], ["ml|milliliter|milliliters|millilitre|millilitres", "mL", 0.001],
        ["gal|gallon|gallons", "gal", 3.785411784], ["cup|cups", "cup", 0.2365882365],
        ["fl oz|fluid ounce|fluid ounces", "fl oz", 0.0295735295625]],
    [["s|sec|second|seconds", "s", 1], ["min|minute|minutes", "min", 60],
        ["h|hr|hour|hours", "h", 3600], ["d|day|days", "d", 86400]],
    [["c|°c|celsius", "°C", 1, 273.15], ["f|°f|fahrenheit", "°F", 5 / 9, 273.15 - 32 * 5 / 9],
        ["k|kelvin", "K", 1]]
];

function arithmetic(text) {
    if (/[\d.]\s+[\d.]/.test(text))
        throw new Error("Invalid number");

    const normalized = text.replace(/[×·]/g, "*").replace(/÷/g, "/").replace(/−/g, "-").replace(/\s+/g, "");
    const tokens = normalized.match(/(?:\d+(?:\.\d*)?|\.\d+)(?:e[+-]?\d+)?|[()+\-*/%^]/gi);
    if (!tokens || tokens.join("") !== normalized)
        throw new Error("Invalid expression");

    let index = 0;

    function take(token) {
        if (tokens[index] !== token)
            return false;

        index++;
        return true;
    }

    function primary() {
        if (take("(")) {
            const value = sum();
            if (!take(")"))
                throw new Error("Missing closing parenthesis");

            return value;
        }

        const value = Number(tokens[index++]);
        if (!Number.isFinite(value))
            throw new Error("Expected a number");

        return value;
    }

    function signedPower() {
        if (take("-"))
            return -signedPower();
        if (take("+"))
            return signedPower();

        const value = primary();
        return take("^") ? Math.pow(value, signedPower()) : value;
    }

    function product() {
        let value = signedPower();
        while (tokens[index] === "*" || tokens[index] === "/" || tokens[index] === "%") {
            const operator = tokens[index++];
            const rhs = signedPower();
            if (operator === "*")
                value *= rhs;
            else if (operator === "/")
                value /= rhs;
            else
                value %= rhs;
        }
        return value;
    }

    function sum() {
        let value = product();
        while (tokens[index] === "+" || tokens[index] === "-") {
            const operator = tokens[index++];
            const rhs = product();
            value += operator === "+" ? rhs : -rhs;
        }
        return value;
    }

    const result = sum();
    if (index !== tokens.length || !Number.isFinite(result))
        throw new Error("Invalid result");

    return result;
}

function formatted(value) {
    if (!Number.isFinite(value))
        throw new Error("Invalid result");

    return String(Number(value.toPrecision(12)));
}

function calculate(input) {
    const text = input.trim().toLowerCase().replace(/^(?:what is|convert)\s+/, "").replace(/\?$/, "");
    if (!text || text.length > 160)
        return "";

    try {
        const conversion = text.match(/^(.+?)\s*([a-z°]+(?:\s+[a-z]+){0,2})\s+(?:to|in)\s+([a-z°]+(?:\s+[a-z]+){0,2})$/);
        if (!conversion)
            return formatted(arithmetic(text));

        const [, amount, source, target] = conversion;
        for (const group of unitGroups) {
            const from = group.find(unit => unit[0].split("|").includes(source.replace(/\s+/g, " ")));
            const to = group.find(unit => unit[0].split("|").includes(target.replace(/\s+/g, " ")));
            if (from && to) {
                const value = (arithmetic(amount) * from[2] + (from[3] ?? 0) - (to[3] ?? 0)) / to[2];
                return formatted(value) + " " + to[1];
            }
        }
    } catch (error) {
        return "";
    }
    return "";
}

const currencyAliases = {
    dollar: "USD", dollars: "USD", yen: "JPY", "japanese yen": "JPY",
    euro: "EUR", euros: "EUR", koruna: "CZK", korun: "CZK", "czech koruna": "CZK",
    pound: "GBP", pounds: "GBP", sterling: "GBP", yuan: "CNY", franc: "CHF"
};

function currencyQuery(input) {
    const text = input.trim().toLowerCase().replace(/^(?:what is|convert)\s+/, "").replace(/\?$/, "");
    const match = text.match(/^([+-]?(?:\d+(?:\.\d*)?|\.\d+))\s*([a-z]+(?: [a-z]+)?)\s+(?:to|in)\s+([a-z]+(?: [a-z]+)?)$/);
    if (!match || text.length > 160)
        return null;

    function code(name) {
        return currencyAliases[name] || (/^[a-z]{3}$/.test(name) ? name.toUpperCase() : "");
    }
    const from = code(match[2]), to = code(match[3]);
    return from && to && !calculate(input) ? { amount: Number(match[1]), from, to } : null;
}

function currencyResult(query, rates) {
    const from = rates[query.from], to = rates[query.to];
    if (!(from > 0 && to > 0))
        return "";
    const value = query.amount * to / from;
    return Number.isFinite(value) ? value.toFixed(2) + " " + query.to : "";
}
