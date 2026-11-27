import sys
path = sys.argv[1]
data = open(path, "rb").read()
if data.startswith(b"\xef\xbb\xbf"):
    open(path, "wb").write(data[3:])
    print("stripped", path)
else:
    print("no bom", path)
