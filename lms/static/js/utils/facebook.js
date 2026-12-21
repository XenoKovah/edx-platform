// OST2: Facebook sharing is not used, so this no longer loads Facebook's SDK from
// connect.facebook.net. The FaceBook object stays so that callers (the stock
// certificate banner) keep working without contacting Facebook.
var FaceBook = (function() {
    return {
        init: function() {},
        share: function() {}
    };
}());
