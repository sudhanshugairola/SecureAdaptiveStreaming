let fs =require("fs");
let path=require("path");
function getAllFiles(dirPath){
    fs.readdirSync(dirPath).forEach(function(file) {
    let filepath = path.join(dirPath , file);
    let stat= fs.statSync(filepath);
    if (stat.isDirectory()) {            
      getAllFiles(filepath);
      function rename(){

        let counter=1

        const files = fs.readdirSync(filepath);
        for (const file of files) {

          let ext=  path.extname(file)

          if (ext==".mp4"){
              const oldPath = path.join(__dirname, filepath, file);
              const newPath = path.join(__dirname, filepath, `e${counter}480${ext}`);
              fs.renameSync(oldPath, newPath);
              console.log(counter)
              counter++
          }
    }
    }

    rename()
    
    function rename1(){

        let counter1=1

        const files = fs.readdirSync(filepath);
        for (const file of files) {

          let ext=  path.extname(file)

          if(ext==".srt"){
              const oldPath = path.join(__dirname, filepath, file);
              const newPath = path.join(__dirname, filepath, `e${counter1}${ext}`);
              fs.renameSync(oldPath, newPath);
            console.log(counter1)
            counter1++


          }
    }
    }

    rename1()
    } else {
          console.info(filepath+ '\n');                      
    }  
    
});  
}
getAllFiles("./Tomb Raider_ The Legend of Lara Croft");