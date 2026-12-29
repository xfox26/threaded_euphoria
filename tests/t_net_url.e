include std/map.e
include std/unittest.e
include std/net/url.e

object o = parse_querystring("name=John&age=18&location=Small+Town%20Ohio")
test_equal("parse_querystring #1", "John", map:get(o, "name"))
test_equal("parse_querystring #2", "18", map:get(o, "age"))
test_equal("parse_querystring #3", "Small Town Ohio", map:get(o, "location"))

test_equal("encode 1", "Hello+%26+World", url:encode("Hello & World"))
test_equal("encode 2", "Hello%20%26%20World", url:encode("Hello & World", "%20"))

test_equal("decode #1", "Hello & World", url:decode("Hello+%26+World"))
test_equal("decode #2", "Hello & World", url:decode("Hello%20%26%20World"))

test_equal("parse #1", { 
    	"http", 
    	"www.debian.org", 
    	80, 
    	"/index.html", 
    	"user", 
    	"pass", 
    	"name=John&age=39" 
    },
    parse("http://user:pass@www.debian.org:80/index.html?name=John&age=39"))

test_equal("parse #2", {
        "ftp",
        "ftp.debian.org",
        0,
        0,
        0,
        0,
        0
    },
    parse("ftp://ftp.debian.org"))

test_equal("parse #3", {
    	"mailto",
    	"spam.com",
    	0,
    	0,
    	"john",
    	0,
    	"subject=Hello+World"
    },
    parse("mailto:john@spam.com?subject=Hello+World"))

test_equal("parse #4", {
    	"ftp",
    	"ftp.debian.org",
    	33,
    	"/file.txt",
    	"anonymous",
    	0,
    	0
	},
    parse("ftp://anonymous@ftp.debian.org:33/file.txt"))

test_equal("parse #5", {
		"mysql",
		"localhost",
		0,
		"/listfilt",
		0,
		0,
		"user=hello&password=goodbye"
	},
	parse("mysql://localhost/listfilt?user=hello&password=goodbye"))

o = parse("http://example.com?name=John&age=18", 1)
test_equal("parse #5", "John", map:get(o[URL_QUERY_STRING], "name"))
test_equal("parse #6", "18", map:get(o[URL_QUERY_STRING], "age"))

-- RFC 3986 unreserved characters & edge cases
test_equal("encode unreserved", "a-z_0.9~", url:encode("a-z_0.9~"))
test_equal("decode malformed %", "abc%ZZ%2", url:decode("abc%ZZ%2"))
test_equal("decode trailing %", "abc%", url:decode("abc%"))

object qs2 = parse_querystring("flag&token=abc==&pct=100%")
test_equal("parse_querystring flag", "", map:get(qs2, "flag"))
test_equal("parse_querystring multi =", "abc==", map:get(qs2, "token"))
test_equal("parse_querystring trailing %", "100%", map:get(qs2, "pct"))

test_equal("parse ipv6 + fragment", {
		"http",
		"::1",
		8080,
		"/api/v1",
		0,
		0,
		"redirect=http://other/x"
	},
	parse("http://[::1]:8080/api/v1?redirect=http://other/x#section"))

test_equal("parse short url", {"http", 0, 0, 0, 0, 0, 0}, parse("http:/"))
test_equal("parse no scheme", 0, parse("example.com/path"))
test_equal("parse colon in query", {
		"https",
		"example.com",
		0,
		"/search",
		0,
		0,
		"t=12:30&from=a@b.com"
	},
	parse("https://example.com/search?t=12:30&from=a@b.com"))

test_report()
