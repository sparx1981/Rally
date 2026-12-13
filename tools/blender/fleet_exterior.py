"""Reusable exterior modules in car space. +Z forward, wheel face +X."""
import __main__ as kit
from __main__ import plate, rod, ring, ink, alloy, rubber, slate, red, orange, gold, tau, sin, cos


def build(t):
    def start(name):
        kit.group=name
        kit.parts[name]=[]

    def stud(x,y,z,r=.009):
        rod("Rivet",(x,y,z),(x,y,z-.011),r,alloy,6)

    n=(10,14,20,28)[t]
    start("Outlet")
    rod("Silencer",(0,0,.09),(0,0,-.009),.081,alloy,n)
    rod("Exhaust_Bore",(0,0,-.009),(0,0,-.014),.061,ink,n)
    if t:
        ring("Silencer",(0,0,-.013),.072,.009,slate,n,5)
    if t>=2:
        ring("Damper_Collar",(0,0,.037),.082,.006,"ab8659",n,5)
    start("FanGuard")
    ring("Lamp_Guard",(0,0,0),.197,.016,alloy,n,6)
    for j in range(4):
        a=tau*(j+.5)/4
        x,y=.197*cos(a),.197*sin(a)
        rod("Rear_Stay",(x,y,.088),(x,y,-.019),.023,slate)
        rod("Guard_Bar",(0,0,-.024),(x,y,-.019),.008,ink,5)
        if t:stud(x,y,-.022,.014)
    rod("Hub_Cap",(0,0,-.02),(0,0,-.046),.043,orange,n)
    if t>=2:ring("Guard_Bar",(0,0,-.022),.115,.005,slate,n,5)
    start("Cooler")
    plate("Beam_Ink",(0,0,0),.68,.189,.09,ink,.025,.004)
    for j in range(3+t):
        plate("Head_Fin",(0,(j/(2+t)-.5)*.126,-.049),.606,.011,.022,slate,.004)
    for s in [-1,1]:
        plate("Sill_Steel",(s*.317,0,-.045),.035,.167,.033,alloy)
        if t:
            for y in [-.06,.06]:stud(s*.317,y,-.062)
    start("Tow")
    plate("Beam_Ink",(0,.035,0),.125,.085,.062,slate,.01)
    plate("Buckle_Webbing",(0,-.029,-.041),.055,.145,.024,red,.007)
    ring("Buckle_Steel",(0,-.116,-.041),.046,.012,red,n,5)
    if t:
        for x in [-.047,.047]:stud(x,.04,-.031)
    start("Vent")
    plate("Side_Laminate",(0,.005,0),.234,.034,.32,orange,.014,.003)
    for j in range(3+t):
        plate("Side_Louvre",(0,.022,j*.238/(2+t)-.119),.186,.021,.027,ink,.009)
    if t>=2:
        for x in [-.101,.101]:
            for z in [-.136,.136]:
                rod("Bonnet_Pin",(x,.021,z),(x,.026,z),.009,alloy,6)
    start("Brace")
    plate("Beam_Ink",(0,0,0),.99,.066,.066,ink,.015)
    plate("Sill_Steel",(0,0,-.034),.95,.034,.012,slate,.012)
    if t:
        for x in [-.43,-.21,.21,.43]:stud(x,0,-.041)
    start("Flap")
    plate("Spare_Tread",(0,0,0),.30,.28,.022,rubber,.025)
    plate("Sill_Steel",(0,.097,-.016),.287,.04,.014,alloy)
    plate("Side_Laminate",(0,-.094,-.013),.249,.021,.007,orange)
    if t:
        for x in [-.107,0,.107]:stud(x,.097,-.024,.012)
    start("Latch")
    plate("Beam_Ink",(0,0,0),.063,.153,.023,ink,.017)
    plate("Buckle_Steel",(0,0,-.014),.041,.102,.022,alloy,.007)
    if t:
        for y in [-.061,.061]:stud(0,y,-.012,.007)
    start("Fin")
    plate("Beam_Ink",(0,0,0),.02,.127,.27,slate,.008)
    plate("Side_Laminate",(0,0,-.139),.021,.108,.013,orange)
    for name,count,col in [('Classic',4,alloy),('Rally',5,slate),('Cross',6,gold),('Centre',1,red)]:
        start(name)
        rod("Hub_Cap",(-.034,0,0),(.008,0,0),.087,ink,n)
        rod("Hub_Nut",(.008,0,0),(.026,0,0),.064 if count==1 else .042,col,6 if count==1 else n)
        if count>1:
            for j in range(count):
                a=tau*j/count
                y,z=.065*cos(a),.065*sin(a)
                rod("Hub_Nut",(.007,y,z),(.022,y,z),.013,alloy,6)
        if t:
            rod("Rivet",(.026,0,0),(.031,0,0),.026,ink,n)
        if t>=2:
            for j in range(8+4*(t-2)):
                a=tau*j/(8+4*(t-2))
                y,z=.214*cos(a),.214*sin(a)
                rod("Beadlock",(-.05,y,z),(.001,y,z),.011,col,6)
        if name=="Cross" and t:
            for j in range(12+6*t):
                a=tau*j/(12+6*t)
                rod("Tyre_Lug",(-.145,.388*cos(a),.388*sin(a)),
                    (-.054,.39*cos(a+.046),.39*sin(a+.046)),.017,rubber,5)
