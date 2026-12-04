using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace Exo.Upgrade {
    public static class Recipes {
        // Guest inputs only. GPU cache data and success/failure marks are machine-specific.
        static readonly string[] Names = { "early-pipelines.txt", "known-shaders.bin", "known-pipelines.bin", "static-samplers.txt" };
        static readonly Regex HexKey = new Regex("^[a-fA-F0-9]{32}$", RegexOptions.CultureInvariant);
        static void Require(bool good, string message) { if (!good) throw new InvalidDataException(message); }
        static uint U32(byte[] b, int at) { return BitConverter.ToUInt32(b, at); }
        static string Hex(byte[] b, int at, int count) { return BitConverter.ToString(b, at, count).Replace("-", ""); }
        static byte[] Take(BinaryReader r, int n) {
            byte[] value = r.ReadBytes(n);
            Require(value.Length == n, "An earlier cache record is incomplete.");
            return value;
        }
        static bool Dxbc(byte[] bytes, int at) {
            return bytes[at] == 68 && bytes[at+1] == 88 && bytes[at+2] == 66 && bytes[at+3] == 67 && U32(bytes,at+20) == 1;
        }
        static string Signature(byte[] h, int at) { return Hex(h,at+4,16) + "/" + U32(h,at+24); }

        // Match full, uncompressed shader containers from the selected game executable.
        // Two byte-identical containers are required before accepting any legacy recipes.
        static Dictionary<string,byte[]> InstalledShaders(string exe) {
            var result = new Dictionary<string,byte[]>(StringComparer.Ordinal);
            using (var scan = File.OpenRead(exe))
            using (var block = new BinaryReader(File.OpenRead(exe)))
            using (var sha = SHA256.Create()) {
                var buffer = new byte[1024*1024+31];
                int tail=0, read;
                while ((read=scan.Read(buffer,tail,buffer.Length-tail))>0) {
                    int n=tail+read;
                    long start=scan.Position-n;
                    for (int i=0; i<=n-32; i++) {
                        i = Array.IndexOf(buffer,(byte)68,i,n-31-i);
                        if (i<0) break;
                        if (!Dxbc(buffer,i)) continue;
                        uint size=U32(buffer,i+24), parts=U32(buffer,i+28);
                        if (parts==0 || parts>128 || size<32+4*parts || size>16*1024*1024 || start+i+size>scan.Length) continue;
                        block.BaseStream.Position=start+i;
                        result[Signature(buffer,i)] = sha.ComputeHash(Take(block,(int)size));
                    }
                    tail=Math.Min(n,31); Buffer.BlockCopy(buffer,n-tail,buffer,0,tail);
                }
            }
            Require(result.Count>=2,"The selected game has insufficient comparable shader containers.");
            return result;
        }
        static HashSet<string> ShaderKeys(string path, Dictionary<string,byte[]> installed, out int anchors) {
            var hashes = new HashSet<string>(StringComparer.Ordinal);
            var matches = new HashSet<string>(StringComparer.Ordinal);
            using (var r=new BinaryReader(File.OpenRead(path)))
            using (var sha=SHA256.Create()) {
                while (r.BaseStream.Position<r.BaseStream.Length) {
                    byte[] head=Take(r,37);
                    uint len=U32(head,33);
                    long pos=r.BaseStream.Position;
                    Require(head[0]<8 && len>=32 && len<=r.BaseStream.Length-pos,"The legacy shader record format is incompatible.");
                    byte[] dx=Take(r,32);
                    Require(Dxbc(dx,0) && U32(dx,24)==len,"The legacy shader container is invalid.");
                    string sig=Signature(dx,0);
                    byte[] expected;
                    if (installed.TryGetValue(sig,out expected)) {
                        r.BaseStream.Position=pos;
                        if (sha.ComputeHash(Take(r,(int)len)).SequenceEqual(expected)) matches.Add(sig);
                    }
                    hashes.Add(Hex(head,0,33));
                    r.BaseStream.Position=pos+len;
                }
            }
            anchors=matches.Count;
            Require(anchors>=2,"The earlier shader book does not match the selected game executable.");
            return hashes;
        }
        static int PipelineKeys(string path, HashSet<string> shaders, HashSet<string> opening, out int count) {
            var found=new HashSet<string>(StringComparer.OrdinalIgnoreCase); count=0;
            using (var r=new BinaryReader(File.OpenRead(path))) {
                while (r.BaseStream.Position<r.BaseStream.Length) {
                    uint length=r.ReadUInt32();
                    // A graphics description holds at most 255 input elements and eight shaders.
                    Require(length>=51 && length<=128*1024 && length<=r.BaseStream.Length-r.BaseStream.Position,
                            "The legacy pipeline record size is incompatible.");
                    byte[] entry=Take(r,(int)length);
                    int stages=entry[16], flag=17+stages*33;
                    Require(stages>=1 && stages<=8 && flag<entry.Length && entry[flag]<=1,"The legacy pipeline header is invalid.");
                    for (int i=0;i<stages;i++)
                        Require(shaders.Contains(Hex(entry,17+i*33,33)),"A pipeline references a missing shader.");
                    if (entry[flag]==0) Require(flag+1==entry.Length,"The legacy compute description is incompatible.");
                    else {
                        // GraphicsState::put uses 489 fixed bytes before the input count.
                        int at=flag+1+489;
                        Require(at<entry.Length,"The legacy graphics state is incomplete.");
                        int elements=entry[at++];
                        for (int i=0;i<elements;i++) {
                            Require(at<entry.Length,"The legacy input descriptor is incomplete.");
                            int size=entry[at++];
                            Require(at+size+24<=entry.Length && Array.IndexOf(entry,(byte)0,at,size)<0,"The legacy input descriptor is invalid.");
                            at+=size+24;
                        }
                        Require(at==entry.Length,"The legacy graphics state is incompatible.");
                    }
                    string key=Hex(entry,0,16); if (opening.Contains(key)) found.Add(key);
                    count++;
                }
            }
            Require(found.Count>0,"The earlier opening list has no usable local recipes.");
            return found.Count;
        }
        public static string Import(string source, string target, string exe) {
            if (Directory.Exists(target) && Directory.EnumerateFileSystemEntries(target).Any()) return null;
            string parent=Directory.GetParent(target).FullName;
            Directory.CreateDirectory(parent);
            string stage=Path.Combine(parent,".exo-recipe-import-"+Guid.NewGuid().ToString("N"));
            Directory.CreateDirectory(stage);
            var inputs=new List<FileStream>();
            try {
                foreach (string name in Names) {
                    string from=Path.Combine(source,name);
                    if (name=="static-samplers.txt" && !File.Exists(from)) continue;
                    inputs.Add(new FileStream(from,FileMode.Open,FileAccess.Read,FileShare.Read));
                }
                // Hold all source inputs against writes while copying a consistent snapshot.
                foreach (var input in inputs) {
                    using (var output=new FileStream(Path.Combine(stage,Path.GetFileName(input.Name)),FileMode.CreateNew,FileAccess.Write,FileShare.None))
                        input.CopyTo(output);
                }
                string early=Path.Combine(stage,Names[0]);
                Require(new FileInfo(early).Length<=4*1024*1024,"The legacy opening list is not recognized.");
                var opening=new HashSet<string>(File.ReadLines(early).Select(s=>s.Trim()).Where(s=>s.Length>0),StringComparer.OrdinalIgnoreCase);
                Require(opening.Count>0 && opening.All(s=>HexKey.IsMatch(s)),"The legacy opening keys are invalid.");
                string samplers=Path.Combine(stage,Names[3]);
                if (File.Exists(samplers)) {
                    Require(new FileInfo(samplers).Length<=128*1024,"The legacy sampler file is not recognized.");
                    Require(File.ReadLines(samplers).Where(s=>s.Trim().Length>0).All(s=>
                        Regex.IsMatch(s.Trim(),@"^[a-fA-F0-9]{1,8}(\s+[a-fA-F0-9]{1,8}){9}$")),"The legacy sampler order is invalid.");
                }
                int anchors, total;
                var shaders=ShaderKeys(Path.Combine(stage,Names[1]),InstalledShaders(exe),out anchors);
                int matched=PipelineKeys(Path.Combine(stage,Names[2]),shaders,opening,out total);
                // Commit the entire coherent input set at once. A concurrent writer that
                // populates the destination makes either operation fail without overwriting it.
                if (Directory.Exists(target)) Directory.Delete(target,false);
                Directory.Move(stage,target);
                return String.Format("Imported {0:N0} matching opening recipes from the earlier local EXO cache. {1:N0} source pipelines and {2:N0} shader records checked, with {3} full shader matches to this game. Driver pipelines will be rebuilt here.",matched,total,shaders.Count,anchors);
            } finally {
                foreach (var input in inputs) input.Dispose();
                if (Directory.Exists(stage)) {
                    foreach (var name in Names) File.Delete(Path.Combine(stage,name));
                    Directory.Delete(stage,false);
                }
            }
        }
    }
}
