package orbitextra

import (
    "fmt"
    "io"
    "net"
    "net/http"
    "net/http/httptest"
    "net/url"
    "testing"
    "time"
    xray "github.com/xtls/libxray/xray"
)
func freePort(t *testing.T) int {
    t.Helper()
    l,err:=net.Listen("tcp","127.0.0.1:0")
    if err!=nil { t.Fatal(err) }
    port:=l.Addr().(*net.TCPAddr).Port
    l.Close()
    return port
}
func checkHTTP(t *testing.T, port int, target string) {
    t.Helper()
    p,_:=url.Parse(fmt.Sprintf("socks5://127.0.0.1:%d",port))
    tr:=&http.Transport{Proxy:http.ProxyURL(p)}
    defer tr.CloseIdleConnections()
    c:=&http.Client{Transport:tr,Timeout:5*time.Second}
    r,err:=c.Get(target)
    if err!=nil { t.Fatal(err) }
    defer r.Body.Close()
    b,err:=io.ReadAll(r.Body)
    if err!=nil || string(b)!="orbit-engine-lab" { t.Fatalf("unexpected echo response") }
}
func TestThreeCoreLifecyclesInOneRuntime(t *testing.T) {
    target:=httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter,r *http.Request){io.WriteString(w,"orbit-engine-lab")}))
    defer target.Close()
    // Existing Xray first, then sing-box then Mihomo. No network beyond localhost.
    port:=freePort(t)
    cfg:=fmt.Sprintf(`{"log":{"loglevel":"none"},"inbounds":[{"listen":"127.0.0.1","port":%d,"protocol":"socks","settings":{"auth":"noauth","udp":true}}],"outbounds":[{"protocol":"freedom","tag":"direct"}]}`,port)
    if err:=xray.RunXray(cfg);err!=nil {t.Fatal(err)}
    checkHTTP(t,port,target.URL)
    if err:=xray.StopXray();err!=nil {t.Fatal(err)}
    port=freePort(t)
    if err:=StartSingBox(port,`{"type":"direct"}`);err!=nil {t.Fatal(err)}
    checkHTTP(t,port,target.URL)
    if err:=StopSingBox();err!=nil {t.Fatal(err)}
    port=freePort(t)
    if err:=StartMihomo(port,t.TempDir(),`{"type":"direct"}`);err!=nil {t.Fatal(err)}
    checkHTTP(t,port,target.URL)
    StopMihomo()
}
