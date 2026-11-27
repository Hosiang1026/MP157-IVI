d=open('/opt/ivi/ivi-shell','rb').read()
for s in (b'FFF6D8', b'FFC050', b'FFFFF6', b'FFF8E0', b'FFE28A'):
    print(s.decode(), d.find(s))
